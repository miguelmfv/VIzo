import uuid

from django.db import models

from django.conf import settings
from django.utils import timezone


# Create your models here.

class Measurement(models.Model):

    user = models.ForeignKey(
        settings.AUTH_USER_MODEL,
        on_delete=models.CASCADE,
        related_name='measurements',
    )

    # dados coletados do Mobile
        # necessário mapear o que será utilizado do ML KIT
    pass


class Format(models.Model):
    name = models.CharField(max_length=120)

    def __str__(self):
        return self.name

    class Meta:
        ordering = ['id', 'name']


class EyeglassFrame(models.Model):
    name = models.CharField(max_length=120)
    format = models.ForeignKey(Format, on_delete=models.CASCADE)
    bridge = models.PositiveIntegerField(null=True, blank=True)
    horizontal = models.PositiveIntegerField(null=True, blank=True)
    vertical = models.PositiveIntegerField(null=True, blank=True)

    def __str__(self):
        return self.name


class Recommendation(models.Model):
    recommendation_uuid = models.UUIDField(default=uuid.uuid4, editable=False, unique=True)
    created_at = models.DateTimeField(auto_now_add=True)
    measurement = models.ForeignKey(Measurement, on_delete=models.CASCADE)
    recommended_format = models.ForeignKey(Format, on_delete=models.CASCADE)
    recommended_frames = models.ManyToManyField(EyeglassFrame, through='frames')

    def __str__(self):
        return self.recommended_format.name


class Frames(models.Model):
    eyeglass_frame = models.ForeignKey(EyeglassFrame, on_delete=models.CASCADE)
    recommendation = models.ForeignKey(Recommendation, on_delete=models.CASCADE)

    class Meta:
        constraints = [
            models.UniqueConstraint(
                fields=["eyeglass_frame", "recommendation"], name="frames_per_recommendation"
            )
        ]