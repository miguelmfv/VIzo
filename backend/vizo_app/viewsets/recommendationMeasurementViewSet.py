import uuid

from django.db.models import Model
from rest_framework import serializers, viewsets, status
from rest_framework.exceptions import ValidationError
from rest_framework.permissions import AllowAny
from rest_framework.response import Response

from vizo_app.models import Recommendation, Measurement
from vizo_app.serializers.recommendationSerializer import RecommendationSerializer

class RecommendationMeasurementViewSet(viewsets.ReadOnlyModelViewSet):

    #permission_classes = [
    #    permissions.IsAuthenticated,
    #    IsOwner,
    #]

    authentication_classes = []
    permission_classes = [AllowAny]

    http_method_names = ["get", "delete"]

    serializer_class = RecommendationSerializer

    def get_queryset(self):
        uuid_param = self.request.query_params.get("uuid")

        if not uuid_param:
            raise ValidationError({
                "error": True,
                "message": "UUID parameter is required."
            })

        try:
            parsed_uuid = uuid.UUID(uuid_param)
        except ValueError:
            raise ValidationError({
                "error": True,
                "message": "Invalid UUID"
            })


        # Pesquisa por uuid: GET /measurement/?uuid=<uuid>
        queryset = Recommendation.objects.filter(
            measurement__client_capture_id=parsed_uuid
        )


        if not queryset:
            return Response({
                "error": True,
                "message": "Measurement not found."
            },
            status=status.HTTP_404_NOT_FOUND)
        return queryset

