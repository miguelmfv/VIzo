import uuid

from rest_framework import viewsets, permissions, status
from rest_framework.response import Response

from user.permissions import IsOwner
from vizo_app.models import Measurement
from vizo_app.serializers.measurementSerializer import MeasurementSerializer
from vizo_app.serializers.measurementListSerializer import MeasurementListSerializer


class MeasurementViewSet(viewsets.ModelViewSet):

    permission_classes = [
        permissions.IsAuthenticated,
        IsOwner,
    ]

    http_method_names = ["get", "post", "delete", "head", "options"]

    def get_serializer_class(self):
        if self.action == "list":
            return MeasurementListSerializer
        return MeasurementSerializer

    def get_queryset(self):
        queryset = (
            Measurement.objects
            .filter(user=self.request.user)
            .select_related("user")
            .order_by("-captured_at")
        )

        # Pesquisa por uuid: GET /measurement/?uuid=<uuid>
        if self.action == "list":
            uuid_param = self.request.query_params.get("uuid")
            if uuid_param:
                try:
                    queryset = queryset.filter(id=uuid.UUID(uuid_param))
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