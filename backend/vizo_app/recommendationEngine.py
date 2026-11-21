"""Adaptador entre a medicao gravada e o pacote de analise `vizo_rosto` (D-57).

Esta e a unica porta do backend para o algoritmo recomendador. A integracao e
por **chamada de funcao direta**, no mesmo processo do Django: nao ha segundo
servico nem chamada HTTP.

O que este modulo garante, e que o resto do backend nao precisa saber:

1. **O contrato de saida** (secao 4 do briefing da rodada 3, tarefa 2) e o
   unico formato que cruza a fronteira::

       {
           "formato_rosto": "oval",
           "ranking_armacoes": [{"posicao": 1, "formato": "quadrado"}, ...],
           "principio": "...",
           "aviso": "...",
           "versao_contrato": 1,
       }

   Ele vem de `Recomendacao.para_contrato_backend()`, o unico metodo autorizado
   a cruzar a fronteira. Nenhuma porcentagem passa (D-66): `probabilidades`,
   `confianca`, `margem_1o_2o` e `features` sao recusados por
   `_validar_contrato`, que **levanta** em vez de filtrar em silencio. A
   checagem aqui e redundante com a que o proprio pacote faz, e e deliberada:
   as duas pontas conferem a mesma regra de forma independente.

2. **A classificacao dos erros.** O chamador recebe `EntradaRecusada` (culpa do
   dado que chegou) ou `DefeitoDeImplantacao` (culpa do ambiente), e nunca uma
   excecao crua do pacote de analise. Isso existe para que nenhuma falha vire
   500 generico.

3. **O modelo NAO e carregado aqui dentro da requisicao.** Medido pelo
   Sextante: `carregar()` custa 2185 ms (500 arvores) e o import do pacote
   outros 1196 ms; com o modelo em memoria, recomendar custa 41 ms. Por isso o
   carregamento acontece uma vez por worker, em
   `VizoAppConfig.ready()`, que chama :func:`carregar_modelo_no_startup`, e o
   modelo fica em `_MODELO`. `recomendar_medicao` apenas o usa. Um
   `gunicorn --workers 2` paga isso duas vezes, uma por worker, e a subida de
   cada worker fica ~3,4 s mais lenta.

O pacote `vizo_rosto` **nao e instalavel por pip** por decisao do repositorio de
analise (D-51: nao ha `[build-system]` no `pyproject.toml`, e um `pip install .`
falha de proposito). Ele e importavel apenas com `src/` no `PYTHONPATH`. Logo a
implantacao precisa de tres coisas no ambiente do backend:

- as dependencias do pacote (`scikit-learn==1.9.1`, `numpy`, `pandas`,
  `joblib`), que a imagem do backend **nao tem hoje**;
- `PYTHONPATH` contendo o `src/` do repositorio de analise (ou o pacote
  copiado para dentro da imagem);
- a setting `VIZO_ROSTO_MODELO_PATH` apontando para o `.joblib`.
"""

from __future__ import annotations

import logging
from typing import Any, Mapping

from django.conf import settings
from django.core.exceptions import ImproperlyConfigured

logger = logging.getLogger(__name__)

#: A unica versao de contrato que este backend sabe gravar. Uma saida com
#: versao diferente e recusada: um contrato v2, mesmo aditivo, precisa de
#: alteracao consciente aqui e possivelmente de migracao.
VERSAO_CONTRATO_ACEITA = 1

#: As chaves que o contrato tem, e nada mais.
CHAVES_CONTRATO = frozenset(
    {"formato_rosto", "ranking_armacoes", "principio", "aviso", "versao_contrato"}
)

#: As chaves que D-66 proibe de cruzar a fronteira.
CHAVES_PROIBIDAS = frozenset({"probabilidades", "confianca", "margem_1o_2o", "features"})

#: O metodo de `vizo_rosto.Recomendacao` que emite o contrato. Entregue pelo
#: Sextante em 7ef4f63 do repositorio de analise. `para_dicionario()` **nao**
#: serve: ele carrega as probabilidades, a confianca e a margem.
NOME_METODO_CONTRATO = "para_contrato_backend"

#: Comandos de gerencia que nao atendem requisicao e, por isso, nao carregam o
#: modelo em `ready()`. O motivo e concreto: `entrypoint.sh` roda `migrate` e
#: `collectstatic` ANTES de subir o servidor, e um modelo ausente ali impediria
#: justamente aplicar a migracao que conserta o banco. O servidor continua
#: falhando alto na subida, que e o que o item 3 da correcao pede.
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

    Acontece quando `VIZO_ROSTO_MODELO_PATH` esta vazia, isto e quando o
    operador nao habilitou o recomendador. Nao e erro do cliente nem bug: o
    chamador grava a medicao e segue sem recomendacao (D-64).

    Nao acontece por arquivo de modelo ausente: isso e
    `DefeitoDeImplantacao` e derruba o processo na subida.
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

    Modelo ausente ou incompativel, features que nao casam com o treino,
    formato de rosto sem regra, `Format` nao semeado ou contrato violado.
    Culpa do servidor. **Nunca** vira erro do cliente e nunca vira 400: nao se
    conserta pedindo nova captura ao usuario.
    """

    def __init__(self, mensagem: str, codigo: str, origem: str = "") -> None:
        super().__init__(mensagem)
        self.codigo = codigo
        self.origem = origem


class ContratoVioladoError(DefeitoDeImplantacao):
    """A saida do recomendador nao obedece ao contrato da secao 4."""


#: O modelo carregado, preenchido por :func:`carregar_modelo_no_startup`.
#: `None` significa recomendador desligado neste processo.
_MODELO: Any = None

#: O modulo `vizo_rosto` ja importado, para nao repetir o import de 1196 ms.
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
            f"({exc}). Ele nao e instalavel por pip (D-51 do repositorio de "
            "analise): e preciso ter o 'src/' daquele repositorio no "
            "PYTHONPATH do backend, ou o pacote copiado para dentro da imagem, "
            "junto das dependencias scikit-learn==1.9.1, numpy, pandas e joblib.",
            codigo="pacote_ausente",
            origem="ImportError",
        ) from exc
    _PACOTE = vizo_rosto
    return _PACOTE


def carregar_modelo_no_startup() -> bool:
    """Importa o pacote e carrega o `.joblib`. Chamada por `AppConfig.ready()`.

    Returns:
        `True` se o recomendador ficou ligado; `False` se a setting
        `VIZO_ROSTO_MODELO_PATH` esta vazia, caso em que o recomendador fica
        desligado e o backend sobe normalmente — a medicao continua sendo
        gravada, so nao ha recomendacao.

    Raises:
        ImproperlyConfigured: se a setting **esta** preenchida mas o pacote nao
            importa, o arquivo nao existe ou o modelo e incompativel. Isso
            derruba o processo na subida, de proposito (item 3 da correcao do
            Maestro): um recomendador explicitamente habilitado e que nao
            carrega e defeito de implantacao, e nao deve virar fallback
            silencioso. Nao ha medicao a proteger aqui, porque nao ha processo.
    """
    global _MODELO

    caminho = (getattr(settings, "VIZO_ROSTO_MODELO_PATH", "") or "").strip()
    if not caminho:
        logger.warning(
            "VIZO_ROSTO_MODELO_PATH esta vazia: o recomendador fica DESLIGADO "
            "neste processo. POST /measurement/ continua gravando medicoes e "
            "respondendo 201, sem Recommendation (D-64)."
        )
        return False

    try:
        pacote = _importar_pacote()
        modelo = pacote.carregar(caminho)
    except DefeitoDeImplantacao as exc:
        raise ImproperlyConfigured(str(exc)) from exc
    except FileNotFoundError as exc:
        # O erro mais provavel na primeira implantacao. Defeito de
        # implantacao, mesmo balde de ModeloIncompativelError: nunca erro do
        # cliente, nunca 400.
        raise ImproperlyConfigured(
            f"VIZO_ROSTO_MODELO_PATH aponta para '{caminho}', que nao existe "
            f"neste processo ({exc}). O recomendador foi habilitado por "
            "configuracao, entao isto e defeito de implantacao e o processo "
            "nao sobe."
        ) from exc
    except Exception as exc:
        # Inclui ModeloIncompativelError, que nao pode ser citado pelo nome
        # antes do import do pacote dar certo.
        raise ImproperlyConfigured(
            f"O modelo em '{caminho}' nao pode ser carregado: "
            f"{type(exc).__name__}: {exc}"
        ) from exc

    _MODELO = modelo
    logger.info(
        "vizo_rosto: modelo carregado de %s (classes=%s, n_features=%d)",
        caminho,
        getattr(modelo, "classes", "?"),
        len(getattr(modelo, "features", ())),
    )
    return True


def modelo_carregado() -> bool:
    """Diz se o recomendador esta ligado neste processo."""
    return _MODELO is not None


def _validar_contrato(contrato: Mapping[str, Any]) -> dict[str, Any]:
    """Recusa qualquer saida que nao seja exatamente o contrato da secao 4.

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

    Nao carrega modelo e nao importa pacote: usa o que `AppConfig.ready()` ja
    deixou em memoria. Custo medido com o modelo carregado: 41 ms.

    Args:
        measurement: a instancia de `vizo_app.models.Measurement`. Somente
            `contours` e lido: as 29 features sao recalculadas inteiramente a
            partir dos contornos.

    Returns:
        O contrato da secao 4, validado e em tipos nativos.

    Raises:
        RecomendadorIndisponivel: recomendador desligado neste processo.
        EntradaRecusada: a medicao nao da para calcular (400 no chamador).
        DefeitoDeImplantacao: ambiente inconsistente (500 e log no chamador).
    """
    if _MODELO is None:
        raise RecomendadorIndisponivel(
            "O recomendador nao esta carregado neste processo. Com "
            "VIZO_ROSTO_MODELO_PATH preenchida o processo nao teria subido, "
            "entao a setting esta vazia e o recomendador esta desligado."
        )

    pacote = _importar_pacote()

    try:
        recomendacao = pacote.recomendar({"contours": measurement.contours}, _MODELO)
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
    except pacote.visagismo.FormatoRostoSemRegraError as exc:
        raise DefeitoDeImplantacao(
            str(exc),
            codigo="formato_rosto_sem_regra",
            origem="FormatoRostoSemRegraError",
        ) from exc

    metodo = getattr(recomendacao, NOME_METODO_CONTRATO, None)
    if not callable(metodo):
        raise DefeitoDeImplantacao(
            f"A Recomendacao do vizo_rosto nao tem o metodo "
            f"'{NOME_METODO_CONTRATO}'. O pacote de analise instalado e "
            "anterior ao contrato da rodada 3, tarefa 2. Nao se usa "
            "para_dicionario() no lugar: ele carrega as probabilidades, a "
            "confianca e a margem, que D-66 proibe.",
            codigo="metodo_de_contrato_ausente",
        )

    return _validar_contrato(metodo())
