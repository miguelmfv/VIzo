import logging
import uuid

from rest_framework import viewsets, permissions, status
from rest_framework.response import Response

from vizo_app.models import Measurement
from vizo_app.recommendationEngine import (
    DefeitoDeImplantacao,
    EntradaRecusada,
    RecomendadorIndisponivel,
    recomendar_medicao,
)
from vizo_app.recommendationService import criar_recomendacao, recomendacao_de
from vizo_app.serializers.measurementSerializer import MeasurementSerializer
from vizo_app.serializers.measurementListSerializer import (
    MeasurementListSerializer,
    prefetch_do_resumo,
)

logger = logging.getLogger(__name__)


class MeasurementViewSet(viewsets.ModelViewSet):
    """
    Medições de captura facial.

    Autenticação JWT obrigatória (decisão D-1 da rodada 1). O isolamento por
    titular vem do filtro de `get_queryset`, não de uma permissão de objeto:
    `IsOwner` compara `obj == request.user` e aqui `obj` é uma `Measurement`,
    então ela nunca concederia acesso a `retrieve`/`destroy`. Filtrar o
    queryset também é o comportamento desejado em termos de privacidade —
    acessar o UUID de outro titular devolve 404, não 403, e portanto não
    confirma a existência daquele registro.

    O `create` grava a medição e **depois** chama o algoritmo recomendador
    (D-57). A semântica dessa segunda etapa está em `_recomendar`.
    """

    permission_classes = [permissions.IsAuthenticated]

    http_method_names = ["get", "post", "delete", "head", "options"]

    def get_serializer_class(self):
        # A escrita sempre usa o serializer completo: um POST nao carrega
        # query params, e sem este ramo o `create` caia no serializer de
        # lista (cujos campos sao todos read_only), que nao sabe gravar.
        if self.action == "create":
            return MeasurementSerializer

        uuid_param = self.request.query_params.get("uuid")

        if not uuid_param:
            return MeasurementListSerializer
        return MeasurementSerializer

    def get_queryset(self):
        # Atendido pelo índice Index(fields=["user", "-captured_at"]) do model.
        queryset = (
            Measurement.objects
            .filter(user=self.request.user)
            .select_related("user")
            .order_by("-captured_at")
        )

        uuid_param = self.request.query_params.get("uuid")

        # Pesquisa por uuid: GET /measurement/?uuid=<uuid>
        if uuid_param:
            try:
                queryset = queryset.filter(
                    client_capture_id=uuid.UUID(uuid_param)
                )
            except ValueError:
                return queryset.none()
        else:
            # Mesma condição de `get_serializer_class`, de propósito: o
            # prefetch existe para alimentar o resumo do card, que só o
            # `MeasurementListSerializer` expõe. Amarrar os dois à mesma
            # condição impede que um dia a lista saia sem o prefetch e volte
            # a fazer uma consulta por linha, ou que o caminho por uuid pague
            # uma consulta que não usa.
            queryset = queryset.prefetch_related(prefetch_do_resumo())

        return queryset

    def create(self, request, *args, **kwargs):
        serializer = self.get_serializer(data=request.data)
        serializer.is_valid(raise_exception=True)

        measurement = serializer.save()
        created = serializer.created

        # A medição está gravada e commitada aqui. Nada abaixo desta linha pode
        # desfazê-la (D-64): a captura biométrica é irrepetível, a recomendação
        # é recalculável. Por isso a recomendação NÃO compartilha transação com
        # a medição, e por isso `_recomendar` nunca propaga exceção.
        falha = self._recomendar(measurement)

        response_serializer = self.get_serializer(measurement)
        codigo_ok = status.HTTP_201_CREATED if created else status.HTTP_200_OK

        if falha is None:
            return Response(response_serializer.data, status=codigo_ok)

        # A medição foi mantida; o corpo diz isso explicitamente para que o
        # cliente não leia um 4xx/5xx como "não gravou" e reenvie para sempre.
        corpo = {
            "error": True,
            "code": falha["code"],
            "message": falha["message"],
            "measurement_saved": True,
            "measurement": response_serializer.data,
        }
        return Response(corpo, status=falha["status"])

    def _recomendar(self, measurement):
        """Roda o recomendador para uma medição já gravada.

        Returns:
            `None` quando não há nada a reportar ao cliente — ou a recomendação
            foi gravada, ou já existia, ou o recomendador está simplesmente
            indisponível no ambiente (caso em que a resposta é o 201/200
            normal, sem recomendação, por D-64). Caso contrário, um dict com
            `status`, `code` e `message` para compor a resposta de erro.

        Esta função **não** levanta. Toda exceção é classificada ou registrada.

        Idempotência: a recomendação só é tentada quando ainda não existe
        nenhuma para esta medição, então um POST repetido nunca gera uma
        segunda `Recommendation`. Quando ainda não existe — inclusive porque
        uma tentativa anterior falhou — ela é tentada de novo, de propósito: a
        recomendação é recalculável e vale se autocorrigir quando o ambiente
        passar a estar completo.
        """
        if recomendacao_de(measurement) is not None:
            return None

        try:
            contrato = recomendar_medicao(measurement)
        except EntradaRecusada as exc:
            # Culpa do dado que chegou: contorno faltando, contagem de pontos
            # errada ou feature não finita. A mensagem do pacote de análise já
            # nomeia o que falta e, no caso de feature não finita, qual feature
            # é a culpada (D-56).
            logger.warning(
                "Recomendador recusou a measurement %s (%s): %s",
                measurement.pk, exc.origem, exc,
            )
            return {
                "status": status.HTTP_400_BAD_REQUEST,
                "code": exc.codigo,
                "message": str(exc),
            }
        except DefeitoDeImplantacao as exc:
            # Culpa do servidor: modelo incompatível, features que não casam
            # com o treino, formato de rosto sem regra, Format não semeado ou
            # contrato violado. Não se conserta pedindo nova captura.
            logger.exception(
                "Defeito de implantação ao recomendar a measurement %s (%s)",
                measurement.pk, exc.origem,
            )
            return {
                "status": status.HTTP_500_INTERNAL_SERVER_ERROR,
                "code": exc.codigo,
                "message": str(exc),
            }
        except RecomendadorIndisponivel as exc:
            # O ambiente não tem o pacote ou o modelo. Não é falha desta
            # requisição: a medição está gravada e a resposta é o 201/200
            # normal, sem recomendação (D-64).
            logger.warning(
                "Recomendador indisponível; measurement %s gravada sem "
                "recomendação: %s",
                measurement.pk, exc,
            )
            return None
        except Exception:
            # Qualquer coisa não prevista. A medição continua gravada.
            logger.exception(
                "Erro inesperado no recomendador; measurement %s gravada sem "
                "recomendação",
                measurement.pk,
            )
            return None

        try:
            criar_recomendacao(measurement, contrato)
        except DefeitoDeImplantacao as exc:
            logger.exception(
                "Não foi possível gravar a Recommendation da measurement %s",
                measurement.pk,
            )
            return {
                "status": status.HTTP_500_INTERNAL_SERVER_ERROR,
                "code": exc.codigo,
                "message": str(exc),
            }
        except Exception:
            logger.exception(
                "Erro inesperado ao gravar a Recommendation da measurement %s",
                measurement.pk,
            )
            return None

        return None
