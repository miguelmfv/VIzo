from rest_framework import viewsets, permissions

from vizo_app.models import Format
from vizo_app.serializers.formatSerializer import FormatSerializer


class FormatViewSet(viewsets.ModelViewSet):
    queryset = Format.objects.all()
    serializer_class = FormatSerializer

    def get_permissions(self):
        # Leitura liberada para qualquer usuário autenticado (o app precisa
        # listar os formatos para exibir/filtrar armações). Escrita restrita
        # a staff, já que isso é dado de catálogo, não algo pertencente ao
        # usuário final (diferente do fluxo do IsOwner usado em User).
        if self.action in ['list', 'retrieve']:
            return [permissions.IsAuthenticated()]
        return [permissions.IsAdminUser()]