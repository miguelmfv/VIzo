"""Adaptador entre a medicao gravada e o pacote de analise `vizo_rosto`.

Esta e a unica porta do backend para o recomendador. A integracao e por chamada
de funcao direta, no mesmo processo do Django (D-57): nao ha segundo servico nem
chamada HTTP. Desde D-85 o pacote e uma copia versionada em
`backend/vizo_rosto/` e os artefatos ficam em `backend/modelos/`, entao nao ha
`PYTHONPATH` a configurar — mas as dependencias do pacote (`scikit-learn`,
`numpy`, `pandas`, `joblib`) so existem dentro do container depois que a imagem
e reconstruida.

Duas garantias que o resto do backend nao precisa conhecer:

1. **O contrato de saida** e o unico formato que cruza a fronteira, e vem de
   `Recomendacao.para_contrato_backend()`. Nenhuma porcentagem passa
   (D-66/D-83): `_validar_contrato` **levanta** em vez de filtrar em silencio,
   porque uma chave proibida descartada sem ruido esconderia uma mudanca de
   contrato do outro lado. A checagem e redundante com a que o proprio pacote
   faz, e a redundancia e deliberada: as duas pontas conferem a mesma regra de
   forma independente.

2. **A classificacao dos erros.** O chamador recebe `EntradaRecusada` (culpa do
   dado que chegou) ou `DefeitoDeImplantacao` (culpa do ambiente), nunca uma
   excecao crua do pacote. Isso existe para que nenhuma falha vire 500 generico.

Desde D-79 a cadeia tem **duas** etapas — formato de rosto e, com as
probabilidades dele, formato de armacao — e a segunda nao e opcional. Os dois
artefatos sao carregados juntos, uma vez por processo, em
`VizoAppConfig.ready()`. Medido: ~2,1 s o de rosto e ~0,13 s o de armacao,
contra ~0,13 s por recomendacao com os dois em memoria. Por isso o carregamento
nunca acontece dentro da requisicao; um `gunicorn --workers 2` paga a subida
duas vezes, uma por worker.
"""

from __future__ import annotations

import logging
from typing import Any, Mapping

from django.conf import settings
from django.core.exceptions import ImproperlyConfigured

logger = logging.getLogger(__name__)

#: A unica versao de contrato que este backend sabe gravar. Uma saida com versao
#: diferente e recusada: um contrato novo, mesmo aditivo, precisa de alteracao
#: consciente aqui e possivelmente de migracao.
VERSAO_CONTRATO_ACEITA = 2

#: As chaves que o contrato tem, e nada mais.
CHAVES_CONTRATO = frozenset(
    {"formato_rosto", "ranking_armacoes", "principio", "aviso", "versao_contrato"}
)

#: As chaves que D-66 proibe de cruzar a fronteira.
CHAVES_PROIBIDAS = frozenset({"probabilidades", "confianca", "margem_1o_2o", "features"})

#: O metodo de `vizo_rosto.Recomendacao` que emite o contrato.
#: `para_dicionario()` **nao** serve: ele carrega as probabilidades, a confianca
#: e a margem.
NOME_METODO_CONTRATO = "para_contrato_backend"

#: Comandos de gerencia que nao atendem requisicao e, por isso, nao carregam os
#: artefatos em `ready()`. O motivo e concreto: `entrypoint.sh` roda `migrate` e
#: `collectstatic` ANTES de subir o servidor, e um artefato ausente ali
#: impediria justamente aplicar a migracao que conserta o banco. O servidor
#: continua falhando alto na subida.
COMANDOS_QUE_NAO_SERVEM = frozenset(
    {
        "migrate",
        "makemigrations",
        "showmigrations",
        "sqlmigrate",
        "collectstatic",
        "createsuperuser",
        "changepassword",
        "dbshell",
        "shell",
        "test",
        "flush",
        "loaddata",
        "dumpdata",
    }
)


class RecomendadorIndisponivel(RuntimeError):
    """O recomendador nao esta ligado neste processo.

    Acontece quando as duas settings de caminho estao vazias, isto e quando o
    operador nao habilitou o recomendador. Nao e erro do cliente nem bug: o
    chamador grava a medicao e segue sem recomendacao (D-64).

    Nao acontece por artefato ausente: isso e `DefeitoDeImplantacao` e derruba o
    processo na subida.
    """


class EntradaRecusada(ValueError):
    """A medicao chegou, mas nao da para calcular features com ela.

    Causa tipica: contorno faltando, contagem de pontos errada ou feature nao
    finita. Culpa do dado que chegou, nao do servidor.
    """

    def __init__(self, mensagem: str, codigo: str, origem: str = "") -> None:
        super().__init__(mensagem)
        self.codigo = codigo
        self.origem = origem


class DefeitoDeImplantacao(RuntimeError):
    """O ambiente esta inconsistente.

    Artefato ausente ou incompativel, features que nao casam com o treino,
    chamada sem o classificador de armacao, `Format` nao semeado ou contrato
    violado. Culpa do servidor. **Nunca** vira erro do cliente e nunca vira
    400: nao se conserta pedindo nova captura ao usuario.
    """

    def __init__(self, mensagem: str, codigo: str, origem: str = "") -> None:
        super().__init__(mensagem)
        self.codigo = codigo
        self.origem = origem


class ContratoVioladoError(DefeitoDeImplantacao):
    """A saida do recomendador nao obedece ao contrato."""


_MODELO: Any = None
_MODELO_ARMACAO: Any = None
_PACOTE: Any = None


def _importar_pacote():
    """Importa `vizo_rosto`, traduzindo a ausencia dele em erro de ambiente."""
    global _PACOTE
    if _PACOTE is not None:
        return _PACOTE
    try:
        import vizo_rosto
    except ImportError as exc:
        raise DefeitoDeImplantacao(
            "O pacote 'vizo_rosto' nao esta importavel neste processo "
            f"({exc}). Ele e uma copia em 'backend/vizo_rosto/' (D-85) e nao e "
            "instalavel por pip (D-51 do repositorio de analise), entao esta "
            "falha e de dependencia, nao de caminho: a imagem precisa ter "
            "scikit-learn==1.9.1, numpy, pandas e joblib, o que exige "
            "reconstrui-la depois que o requirements.txt mudou.",
            codigo="pacote_ausente",
            origem="ImportError",
        ) from exc
    _PACOTE = vizo_rosto
    return _PACOTE


def _carregar(funcao, caminho: str, setting: str):
    """Carrega um dos dois artefatos, traduzindo falha em `ImproperlyConfigured`.

    Qualquer falha aqui derruba o processo na subida, de proposito: um
    recomendador explicitamente habilitado e que nao carrega e defeito de
    implantacao, nao caso de fallback silencioso. D-64 protege a medicao contra
    falha do recomendador, nao contra um backend que nao sobe — e nao ha medicao
    a proteger quando nao ha processo.
    """
    try:
        return funcao(caminho)
    except FileNotFoundError as exc:
        raise ImproperlyConfigured(
            f"{setting} aponta para '{caminho}', que nao existe neste processo "
            f"({exc}). O recomendador foi habilitado por configuracao, entao "
            "isto e defeito de implantacao e o processo nao sobe."
        ) from exc
    except Exception as exc:
        # Inclui ModeloIncompativelError, que nao pode ser citado pelo nome
        # antes de o import do pacote dar certo.
        raise ImproperlyConfigured(
            f"O artefato de {setting} em '{caminho}' nao pode ser carregado: "
            f"{type(exc).__name__}: {exc}"
        ) from exc


def carregar_modelo_no_startup() -> bool:
    """Importa o pacote e carrega os dois artefatos. Chamada por `ready()`.

    Returns:
        `True` se o recomendador ficou ligado; `False` se as duas settings de
        caminho estao vazias, caso em que o recomendador fica desligado e o
        backend sobe normalmente — a medicao continua sendo gravada, so nao ha
        recomendacao.

    Raises:
        ImproperlyConfigured: se apenas uma das duas settings esta preenchida,
            ou se estao as duas e algum artefato nao carrega.
    """
    global _MODELO, _MODELO_ARMACAO

    rosto = (getattr(settings, "VIZO_ROSTO_MODELO_PATH", "") or "").strip()
    armacao = (getattr(settings, "VIZO_ARMACAO_MODELO_PATH", "") or "").strip()

    if not rosto and not armacao:
        logger.warning(
            "VIZO_ROSTO_MODELO_PATH e VIZO_ARMACAO_MODELO_PATH estao vazias: o "
            "recomendador fica DESLIGADO neste processo. POST /measurement/ "
            "continua gravando medicoes e respondendo 201, sem Recommendation "
            "(D-64)."
        )
        return False

    # Meio recomendador nao existe. Desde D-79 a cadeia tem duas etapas e a
    # segunda nao e opcional, entao uma setting preenchida e a outra vazia e
    # configuracao pela metade: subir assim produziria um processo que aceita
    # medicoes e falha em toda recomendacao, o que e pior que nao subir.
    if not rosto or not armacao:
        if not armacao:
            faltando, preenchida = "VIZO_ARMACAO_MODELO_PATH", "VIZO_ROSTO_MODELO_PATH"
        else:
            faltando, preenchida = "VIZO_ROSTO_MODELO_PATH", "VIZO_ARMACAO_MODELO_PATH"
        raise ImproperlyConfigured(
            f"{preenchida} esta preenchida e {faltando} esta vazia. O "
            "recomendador tem duas etapas desde D-79 e a segunda nao e "
            f"opcional. Preencha {faltando} com o caminho do .joblib "
            "correspondente, ou deixe as duas vazias para desligar o "
            "recomendador."
        )

    try:
        pacote = _importar_pacote()
    except DefeitoDeImplantacao as exc:
        raise ImproperlyConfigured(str(exc)) from exc

    _MODELO = _carregar(pacote.carregar, rosto, "VIZO_ROSTO_MODELO_PATH")
    _MODELO_ARMACAO = _carregar(
        pacote.carregar_armacao, armacao, "VIZO_ARMACAO_MODELO_PATH"
    )

    logger.info(
        "vizo_rosto: artefato de rosto carregado de %s (classes=%s, "
        "n_features=%d); artefato de armacao carregado de %s (classes=%s)",
        rosto,
        getattr(_MODELO, "classes", "?"),
        len(getattr(_MODELO, "features", ())),
        armacao,
        getattr(_MODELO_ARMACAO, "classes", "?"),
    )
    return True


def modelo_carregado() -> bool:
    """Diz se o recomendador esta ligado neste processo, com as duas etapas."""
    return _MODELO is not None and _MODELO_ARMACAO is not None


def _validar_contrato(contrato: Mapping[str, Any]) -> dict[str, Any]:
    """Recusa qualquer saida que nao seja exatamente o contrato acordado.

    Levanta em vez de filtrar: uma chave proibida que aparecesse e fosse
    descartada em silencio esconderia uma mudanca de contrato do outro lado.
    """
    if not isinstance(contrato, Mapping):
        raise ContratoVioladoError(
            f"O recomendador devolveu {type(contrato).__name__}, nao um dicionario.",
            codigo="contrato_violado",
        )

    chaves = set(contrato)

    proibidas = sorted(chaves & CHAVES_PROIBIDAS)
    if proibidas:
        raise ContratoVioladoError(
            "A saida do recomendador trouxe chave(s) proibida(s) por D-66: "
            f"{proibidas}. Nenhuma porcentagem pode cruzar a fronteira.",
            codigo="contrato_violado",
        )

    faltando = sorted(CHAVES_CONTRATO - chaves)
    if faltando:
        raise ContratoVioladoError(
            f"A saida do recomendador nao tem a(s) chave(s) {faltando}.",
            codigo="contrato_violado",
        )

    sobrando = sorted(chaves - CHAVES_CONTRATO)
    if sobrando:
        raise ContratoVioladoError(
            "A saida do recomendador trouxe chave(s) nao previstas no "
            f"contrato: {sobrando}.",
            codigo="contrato_violado",
        )

    versao = contrato["versao_contrato"]
    if versao != VERSAO_CONTRATO_ACEITA:
        raise ContratoVioladoError(
            f"O recomendador emitiu versao_contrato={versao!r}, e este backend "
            f"so sabe gravar a versao {VERSAO_CONTRATO_ACEITA}.",
            codigo="contrato_violado",
        )

    ranking = contrato["ranking_armacoes"]
    if not isinstance(ranking, list) or not ranking:
        raise ContratoVioladoError(
            "O 'ranking_armacoes' precisa ser uma lista nao vazia, e veio "
            f"{type(ranking).__name__}.",
            codigo="contrato_violado",
        )
    for i, entrada in enumerate(ranking):
        if not isinstance(entrada, Mapping) or set(entrada) != {"posicao", "formato"}:
            raise ContratoVioladoError(
                f"A entrada {i} do ranking deveria ter exatamente as chaves "
                f"'posicao' e 'formato', e veio {entrada!r}.",
                codigo="contrato_violado",
            )

    # Normaliza para tipos nativos antes de gravar em JSONField.
    return {
        "formato_rosto": str(contrato["formato_rosto"]),
        "ranking_armacoes": [
            {"posicao": int(e["posicao"]), "formato": str(e["formato"])} for e in ranking
        ],
        "principio": str(contrato["principio"]),
        "aviso": str(contrato["aviso"]),
        "versao_contrato": int(versao),
    }


def recomendar_medicao(measurement) -> dict[str, Any]:
    """Executa o recomendador para uma `Measurement` ja gravada.

    Nao carrega artefato e nao importa pacote: usa o que `AppConfig.ready()` ja
    deixou em memoria.

    Args:
        measurement: a instancia de `vizo_app.models.Measurement`. Somente
            `contours` e lido: as 29 features sao recalculadas inteiramente a
            partir dos contornos.

    Returns:
        O contrato, validado e em tipos nativos.

    Raises:
        RecomendadorIndisponivel: recomendador desligado neste processo.
        EntradaRecusada: a medicao nao da para calcular (400 no chamador).
        DefeitoDeImplantacao: ambiente inconsistente (500 e log no chamador).
    """
    if _MODELO is None or _MODELO_ARMACAO is None:
        raise RecomendadorIndisponivel(
            "O recomendador nao esta carregado neste processo. Com as settings "
            "de caminho preenchidas o processo nao teria subido, entao elas "
            "estao vazias e o recomendador esta desligado."
        )

    pacote = _importar_pacote()

    try:
        recomendacao = pacote.recomendar(
            {"contours": measurement.contours}, _MODELO, _MODELO_ARMACAO
        )
    except pacote.EntradaInvalidaError as exc:
        raise EntradaRecusada(
            str(exc), codigo="entrada_invalida", origem="EntradaInvalidaError"
        ) from exc
    except pacote.FeatureNaoFinitaError as exc:
        # A mensagem do pacote ja nomeia cada feature culpada e o valor dela
        # (D-56); ela e repassada inteira de proposito.
        raise EntradaRecusada(
            str(exc), codigo="feature_nao_finita", origem="FeatureNaoFinitaError"
        ) from exc
    except pacote.FeaturesIncompativeisError as exc:
        raise DefeitoDeImplantacao(
            str(exc),
            codigo="features_incompativeis",
            origem="FeaturesIncompativeisError",
        ) from exc
    except pacote.ModeloIncompativelError as exc:
        raise DefeitoDeImplantacao(
            str(exc), codigo="modelo_incompativel", origem="ModeloIncompativelError"
        ) from exc
    except pacote.ModeloDeArmacaoAusenteError as exc:
        # Chamada escrita para a assinatura de antes de D-79, sem o segundo
        # classificador. Defeito de chamada, nunca do dado.
        raise DefeitoDeImplantacao(
            str(exc),
            codigo="modelo_de_armacao_ausente",
            origem="ModeloDeArmacaoAusenteError",
        ) from exc
    except pacote.ProbabilidadeDeRostoAusenteError as exc:
        # O artefato de armacao em uso exige as probabilidades de rosto e elas
        # nao chegaram. Defeito de ambiente: artefato treinado com um conjunto
        # de entrada e chamado com outro.
        raise DefeitoDeImplantacao(
            str(exc),
            codigo="probabilidade_de_rosto_ausente",
            origem="ProbabilidadeDeRostoAusenteError",
        ) from exc

    metodo = getattr(recomendacao, NOME_METODO_CONTRATO, None)
    if not callable(metodo):
        raise DefeitoDeImplantacao(
            f"A Recomendacao do vizo_rosto nao tem o metodo "
            f"'{NOME_METODO_CONTRATO}'. A copia do pacote em "
            "'backend/vizo_rosto/' esta desatualizada em relacao ao "
            "repositorio de analise. Nao se usa para_dicionario() no lugar: "
            "ele carrega as probabilidades, a confianca e a margem, que D-66 "
            "proibe.",
            codigo="metodo_de_contrato_ausente",
        )

    return _validar_contrato(metodo())
