import logging

from django.db.models import Prefetch
from rest_framework import serializers

from vizo_app.models import Measurement, Recommendation

logger = logging.getLogger(__name__)

#: Nome do atributo em que `prefetch_do_resumo()` deposita as recomendações de
#: cada medição. O serializer lê daqui quando o atributo existe, e só cai para
#: consulta por linha quando ele não existe.
ATRIBUTO_DO_PREFETCH = "recomendacoes_recentes"

#: Campos que o resumo precisa da `Recommendation`. `advisory` fica de fora de
#: propósito: é o aviso de rascunho inteiro, centenas de caracteres que não
#: aparecem no card, multiplicados pelo número de linhas da lista.
CAMPOS_DO_RESUMO = ("id", "measurement_id", "created_at", "face_shape", "frame_ranking")

#: Ordenação do desempate. `created_at` é `auto_now_add` com precisão de
#: microssegundo, então a chance de empate é remota — mas `Recommendation` não
#: tem `Meta.ordering`, e sem o `-id` um empate devolveria a ordem que o MySQL
#: quisesse. Determinismo aqui não é luxo: o card mostraria valores diferentes
#: a cada carregamento, e esse é o tipo de defeito que ninguém reproduz depois.
ORDEM_MAIS_RECENTE_PRIMEIRO = ("-created_at", "-id")


def prefetch_do_resumo():
    """Prefetch que evita o N+1 do resumo na listagem de medições.

    Sem isso, cada linha da lista faria a sua própria consulta de
    `Recommendation` — 38 medições, 38 consultas. Com isso, a lista inteira
    custa **uma** consulta a mais, qualquer que seja o número de linhas.

    Por que `Prefetch` e não `Subquery`: `frame_ranking` é `JSONField`, e
    trazê-lo por subconsulta anotada obrigaria a confiar na conversão de JSON
    do driver do MySQL dentro de um `Subquery`. O ganho seria uma consulta a
    menos; o risco é silencioso (string onde se espera lista). Duas consultas
    constantes resolvem o problema que a tarefa pede.

    A lista vem ordenada da mais recente para a mais antiga, então quem lê
    pega o elemento `[0]`.
    """
    return Prefetch(
        "recommendation_set",
        queryset=(
            Recommendation.objects
            .only(*CAMPOS_DO_RESUMO)
            .order_by(*ORDEM_MAIS_RECENTE_PRIMEIRO)
        ),
        to_attr=ATRIBUTO_DO_PREFETCH,
    )


def _formato_da_primeira_posicao(frame_ranking):
    """Devolve o `formato` da entrada de `posicao` 1, ou `None`.

    Procura a posição 1 **pelo valor do campo**, não pelo índice: `posicao` é o
    que D-62 define como a ordem, e nada no banco garante que o primeiro
    elemento da lista seja o primeiro colocado — `frame_ranking` é um
    `JSONField` sem validação de esquema, que qualquer caminho de escrita pode
    preencher.

    Devolve `None`, e nunca levanta, para qualquer conteúdo que não case com o
    contrato (caminho 4 de D-75). Chutar o elemento `[0]` quando não há posição
    1 seria inventar o principal formato recomendado.
    """
    if not isinstance(frame_ranking, list):
        return None

    for entrada in frame_ranking:
        if not isinstance(entrada, dict):
            continue
        if entrada.get("posicao") != 1:
            continue
        formato = entrada.get("formato")
        if isinstance(formato, str) and formato.strip():
            return formato.strip()
        return None

    return None


class MeasurementListSerializer(serializers.ModelSerializer):
    """Resumo de uma medição para o card da tela principal.

    Acrescenta dois campos planos e nuláveis, `face_shape` e
    `top_frame_format`, para que o card não precise de uma chamada por linha
    (D-76).

    **Os dois campos são de vocabulários diferentes e não podem ser cruzados.**
    `face_shape` é formato de **rosto** (4 valores: `diamante`, `oval`,
    `quadrado`, `redondo`); `top_frame_format` é formato de **armação** (7
    valores). `quadrado` e `redondo` existem nos dois com significados
    distintos.

    Nenhuma probabilidade, confiança ou margem atravessa este serializer
    (D-66) — nem existe campo no model que guarde isso.

    Os dois vêm `null` juntos, nunca um sem o outro, quando não há recomendação
    utilizável. Os quatro caminhos de D-75:

    1. a medição não tem `Recommendation`;
    2. a `Recommendation` mais recente tem `face_shape` em branco;
    3. ela tem `frame_ranking` vazio, ou sem uma entrada de `posicao` 1;
    4. a leitura falhou.

    O caminho 2 e o 3 não são hipótese: as duas `Recommendation` que já existem
    no banco (18/09 e 08/11) foram criadas por um caminho que não é o
    recomendador e têm os dois campos em branco.

    Por que não se usa `recommended_format.name`, que seria uma coluna só:
    aquele FK aponta para a tabela `Format`, que hoje tem linhas em inglês e
    linhas que não são formato de armação — as duas `Recommendation` antigas
    apontam para `hexagonal` e `diamond`. Lê-lo colocaria `diamond`, que é
    formato de **rosto**, no campo de armação do card. `frame_ranking` está
    vazio nessas linhas e por isso devolve `null`, que é a resposta correta.
    """

    user_name = serializers.SerializerMethodField()
    face_shape = serializers.SerializerMethodField()
    top_frame_format = serializers.SerializerMethodField()

    class Meta:
        model = Measurement
        fields = [
            "client_capture_id",
            "user_name",
            "captured_at",
            "face_shape",
            "top_frame_format",
        ]
        read_only_fields = fields

    def get_user_name(self, obj):
        user = obj.user
        return user.get_full_name() or user.get_username()

    def get_face_shape(self, obj):
        return self._resumo(obj)["face_shape"]

    def get_top_frame_format(self, obj):
        return self._resumo(obj)["top_frame_format"]

    # ------------------------------------------------------------------ interno

    def _resumo(self, obj):
        """Resolve o par (rosto, armação) uma única vez por medição.

        Os dois campos saem da mesma `Recommendation`, e o DRF chama um método
        por campo. Sem este memo, o caminho de contingência (sem prefetch)
        faria duas consultas por linha em vez de uma.
        """
        cache = self.__dict__.setdefault("_cache_do_resumo", {})
        chave = obj.pk
        if chave not in cache:
            cache[chave] = self._calcular_resumo(obj)
        return cache[chave]

    def _calcular_resumo(self, obj):
        vazio = {"face_shape": None, "top_frame_format": None}

        try:
            recomendacao = self._recomendacao_mais_recente(obj)
            if recomendacao is None:
                return vazio

            face_shape = (recomendacao.face_shape or "").strip() or None
            top_frame_format = _formato_da_primeira_posicao(recomendacao.frame_ranking)
        except Exception:
            # Caminho 4 de D-75. O card é um extra da listagem: um resumo
            # ilegível não pode derrubar a tela que mostra as medições.
            logger.exception(
                "Falha ao montar o resumo da recomendação da measurement %s",
                getattr(obj, "pk", "?"),
            )
            return vazio

        # Tudo ou nada, de propósito. "rosto quadrado · armação a definir"
        # afirmaria que houve recomendação e esconderia que metade dela não
        # existe; e com `frame_ranking` vazio não houve recomendação nenhuma.
        if face_shape is None or top_frame_format is None:
            return vazio

        return {"face_shape": face_shape, "top_frame_format": top_frame_format}

    @staticmethod
    def _recomendacao_mais_recente(obj):
        prefetchadas = getattr(obj, ATRIBUTO_DO_PREFETCH, None)

        if prefetchadas is not None:
            # Já vem ordenada por `prefetch_do_resumo()`.
            return prefetchadas[0] if prefetchadas else None

        # Contingência: o serializer usado sem o prefetch do viewset. Correto,
        # mas uma consulta por linha — a listagem **tem** de usar o prefetch.
        return (
            Recommendation.objects
            .filter(measurement=obj)
            .only(*CAMPOS_DO_RESUMO)
            .order_by(*ORDEM_MAIS_RECENTE_PRIMEIRO)
            .first()
        )
