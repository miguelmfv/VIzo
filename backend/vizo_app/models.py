import uuid
from os import name

from django.db import models

# Create your models here.

class Measurement(models.Model):
    # user ID vinculado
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
    brige = models.PositiveIntegerField(null=True)
    horizontal = models.PositiveIntegerField(null=True)
    vertical = models.PositiveIntegerField(null=True)

    def __str__(self):
        return self.name


class Recommendation(models.Model):
    recommendation_uuid = models.UUIDField(default=uuid.uuid4, editable=False)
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