from rest_framework.routers import DefaultRouter
from vizo_app.viewsets.eyeglassFrameViewset import EyeglassFrameViewSet
from vizo_app.viewsets.formatViewset import FormatViewSet


router = DefaultRouter()
router.register('format', FormatViewSet, basename='format')
router.register('eyeglass-frame', EyeglassFrameViewSet, basename='eyeglassFrame')

urlpatterns = router.urls