from django.contrib import admin

from .models import Format, Recommendation

# Register your models here.

# admin.site.register(Format)

@admin.register(Format)
class FormatAdmin(admin.ModelAdmin):
    list_display = ['id','name',]
    search_fields = ['name',]