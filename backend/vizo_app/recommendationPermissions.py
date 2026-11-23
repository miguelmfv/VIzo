import hmac

from django.conf import settings
from rest_framework import permissions


class HasRecommendationServiceToken(permissions.BasePermission):
    """Permite a criação de Recommendation apenas para o serviço interno do
    algoritmo de decisão, autenticado via token estático enviado em header.
    """

    header_name = 'X-Recommendation-Service-Token'

    def has_permission(self, request, view):
        expected = getattr(settings, 'RECOMMENDATION_SERVICE_TOKEN', None)
        received = request.headers.get(self.header_name)
        if not expected or not received:
            return False
        # compare_digest evita timing attack na comparação da string.
        return hmac.compare_digest(str(expected), str(received))


class IsRecommendationOwner(permissions.BasePermission):
    """Recommendation não tem FK direta pra User: o dono sai de
    measurement.user. Staff tem acesso irrestrito.

    `has_permission` é obrigatório aqui. Sem ele o padrão é `True`, e como o
    viewset substitui o `IsAuthenticated` global, o `list` ficaria aberto a
    anônimo — `has_object_permission` não roda em list.
    """

    def has_permission(self, request, view):
        return bool(request.user and request.user.is_authenticated)

    def has_object_permission(self, request, view, obj):
        if request.user.is_staff:
            return True
        return obj.measurement.user_id == request.user.id
