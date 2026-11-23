from django.contrib import admin

from .models import Format, Recommendation, Measurement, EyeglassFrame


# Register your models here.

# admin.site.register(Format)

@admin.register(Format)
class FormatAdmin(admin.ModelAdmin):
    list_display = ['id','name',]
    search_fields = ['name',]


@admin.register(Measurement)
class MeasurementAdmin(admin.ModelAdmin):
    list_display = ['id','user', 'client_capture_id', 'captured_at']
    search_fields = ['id', 'user']


@admin.register(EyeglassFrame)
class EyeglassFrameAdmin(admin.ModelAdmin):
    list_display = ['id', 'name', 'format', 'bridge', 'horizontal', 'vertical']
    search_fields = ['name', 'format']


@admin.register(Recommendation)
class RecommendationAdmin(admin.ModelAdmin):
    list_display = [
        'id', 'recommendation_uuid', 'measurement', 'recommended_format',
    ] # 'recommended_frames' - necessário ver como mostrar many objects
    search_fields = ['measurement', 'recommendation_uuid']