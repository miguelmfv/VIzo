from rest_framework_simplejwt.views import TokenObtainPairView

from user.serializers.customTokenSerializer import CustomTokenObtainPairSerializer


class CustomTokenObtainPairView(TokenObtainPairView):
    serializer_class = CustomTokenObtainPairSerializer