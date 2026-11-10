import uuid

from rest_framework import viewsets, permissions, status
from rest_framework.response import Response

from vizo_app.models import Measurement
from vizo_app.serializers.measurementSerializer import MeasurementSerializer
from vizo_app.serializers.measurementListSerializer import MeasurementListSerializer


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

        return queryset

    def create(self, request, *args, **kwargs):
        serializer = self.get_serializer(data=request.data)
        serializer.is_valid(raise_exception=True)

        measurement = serializer.save()
        created = serializer.created

        response_serializer = self.get_serializer(measurement)

        return Response(
            response_serializer.data,
            status=status.HTTP_201_CREATED if created else status.HTTP_200_OK,
        )
