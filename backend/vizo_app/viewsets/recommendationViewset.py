from rest_framework import mixins, viewsets

from vizo_app.models import Recommendation
from vizo_app.recommendationPermissions import HasRecommendationServiceToken, IsRecommendationOwner
from vizo_app.serializers.recommendationSerializer import RecommendationSerializer, RecommendationCreateSerializer


class RecommendationViewSet(
    mixins.CreateModelMixin,
    mixins.ListModelMixin,
    mixins.RetrieveModelMixin,
    mixins.DestroyModelMixin,
    viewsets.GenericViewSet,
):
    lookup_field = 'recommendation_uuid'
    lookup_value_regex = '[0-9a-fA-F-]{36}'

    def get_queryset(self):
        queryset = Recommendation.objects.select_related(
            'recommended_format', 'measurement'
        ).prefetch_related('recommended_frames')

        user = self.request.user
        if not user.is_authenticated:
            return queryset.none()
        if user.is_staff:
            return queryset

        # Não-staff só enxerga o que é seu. Isso faz um retrieve de uuid alheio
        # cair em 404, não 403 — evita confirmar pra quem pergunta se aquela
        # uuid existe.
        return queryset.filter(measurement__user=user)

    def get_serializer_class(self):
        if self.action == 'create':
            return RecommendationCreateSerializer
        return RecommendationSerializer

    def get_permissions(self):
        if self.action == 'create':
            return [HasRecommendationServiceToken()]
        return [IsRecommendationOwner()]
