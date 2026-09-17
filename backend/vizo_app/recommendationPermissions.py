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
    """Recommendation não tem FK direta pra User — o dono é resolvido via
    measurement.user. Ajustar o nome do atributo abaixo se no model
    Measurement o campo se chamar diferente de `user`.

    Staff tem acesso irrestrito (retrieve/destroy), alinhado com a regra
    que você descreveu pro delete.
    """

    def has_object_permission(self, request, view, obj):
        if request.user.is_staff:
            return True
        return obj.measurement.user_id == request.user.id