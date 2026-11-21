"""Persistencia da recomendacao: do contrato do `vizo_rosto` para o banco.

Separado de `recommendationEngine.py` de proposito. O engine nao conhece model
nenhum do Django, so o pacote de analise; este modulo nao conhece o pacote de
analise, so o contrato ja validado. Assim o engine pode ser exercitado sem
banco, e este modulo pode ser exercitado sem o pacote instalado.

Semantica de D-64, que este modulo preserva: a medicao ja esta gravada quando
qualquer funcao daqui e chamada, e nada aqui a apaga. A transacao envolve
**apenas** a insercao da `Recommendation`.
"""

from __future__ import annotations

import logging
from typing import Any, Mapping

from django.db import transaction

from vizo_app.models import Format, Recommendation
from vizo_app.recommendationEngine import DefeitoDeImplantacao

logger = logging.getLogger(__name__)


def recomendacao_de(measurement) -> Recommendation | None:
    """Devolve a `Recommendation` que ja existe para esta medicao, se existir.

    `Recommendation.measurement` e uma FK comum, nao um `OneToOneField`, entao
    nada no banco impede duas linhas para a mesma medicao. Esta consulta e o
    que sustenta a idempotencia exigida em A4: um POST repetido encontra a
    recomendacao que ja existe e nao gera uma segunda.
    """
    return (
        Recommendation.objects
        .filter(measurement=measurement)
        .order_by("id")
        .first()
    )


def _resolver_format(nome_do_formato: str) -> Format:
    """Encontra a linha de `Format` do formato de armacao em primeiro lugar.

    `recommended_format` e NOT NULL, entao sem esta linha nada pode ser gravado
    (D-65). A busca e `iexact` porque a tabela de desenvolvimento tem linhas
    inseridas a mao, com caixa que nao se pode pressupor.

    Se a linha nao existir, isto e defeito de implantacao e nao erro do
    cliente: significa que a data migration de semeadura nao rodou, ou que o
    vocabulario da tabela divergiu do vocabulario do recomendador.
    """
    formato = (
        Format.objects
        .filter(name__iexact=nome_do_formato.strip())
        .order_by("id")
        .first()
    )
    if formato is None:
        disponiveis = sorted(Format.objects.values_list("name", flat=True))
        raise DefeitoDeImplantacao(
            f"O recomendador colocou '{nome_do_formato}' em primeiro lugar, mas "
            f"nao existe linha correspondente na tabela Format. Nomes "
            f"presentes: {disponiveis}. Rode a data migration de semeadura dos "
            f"7 formatos de armacao (D-65).",
            codigo="format_nao_semeado",
        )
    return formato


def criar_recomendacao(measurement, contrato: Mapping[str, Any]) -> Recommendation:
    """Grava a `Recommendation` a partir do contrato ja validado.

    `recommended_frames` fica **vazio** nesta tarefa, por D-67: vincular frames
    concretos do catalogo e trabalho de outra tarefa.

    Args:
        measurement: a medicao ja gravada.
        contrato: a saida de `recommendationEngine.recomendar_medicao`.

    Returns:
        A `Recommendation` criada.

    Raises:
        DefeitoDeImplantacao: se o primeiro colocado do ranking nao tiver
            linha em `Format`.
    """
    primeiro = contrato["ranking_armacoes"][0]["formato"]
    formato = _resolver_format(primeiro)

    with transaction.atomic():
        recomendacao = Recommendation.objects.create(
            measurement=measurement,
            recommended_format=formato,
            face_shape=contrato["formato_rosto"],
            frame_ranking=contrato["ranking_armacoes"],
            advisory=contrato["aviso"],
        )

    logger.info(
        "Recommendation %s criada para measurement %s: rosto=%s ranking=%s",
        recomendacao.recommendation_uuid,
        measurement.pk,
        recomendacao.face_shape,
        [e["formato"] for e in recomendacao.frame_ranking],
    )
    return recomendacao
