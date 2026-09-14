from rest_framework import permissions


class IsOwner(permissions.BasePermission):
    """
    Permite escrita (update/delete) apenas se o objeto acessado
    for o próprio usuário autenticado na requisição.
    """

    def has_object_permission(self, request, view, obj):
        return obj == request.user