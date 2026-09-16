from rest_framework import viewsets, permissions

from vizo_app.models import EyeglassFrame
from vizo_app.serializers.eyeglassFrameSerializer import EyeglassFrameSerializer


class EyeglassFrameViewSet(viewsets.ModelViewSet):
    queryset = EyeglassFrame.objects.select_related('format').all()
    serializer_class = EyeglassFrameSerializer

    def get_permissions(self):
        if self.action in ['list', 'retrieve']:
            return [permissions.AllowAny()]
        return [permissions.IsAdminUser()]

    def get_queryset(self):
        queryset = super().get_queryset()
        # Suporte a filtro por formato via querystring, ex:
        # /api/eyeglass-frames/?format=2
        # Útil desde já para o mobile filtrar por formato recomendado.
        format_id = self.request.query_params.get('format_id')
        if format_id is not None:
            queryset = queryset.filter(format_id=format_id)
        return queryset