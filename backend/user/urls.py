from rest_framework.routers import DefaultRouter

from user.viewsets.userViewset import UserViewset

router = DefaultRouter()

router.register('user', UserViewset, basename='user')

urlpatterns = router.urls