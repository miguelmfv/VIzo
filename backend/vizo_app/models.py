import datetime
import uuid

from django.db import models

from django.conf import settings
from django.utils import timezone

class Measurement(models.Model):

    user = models.ForeignKey(
        settings.AUTH_USER_MODEL,
        on_delete=models.CASCADE,
        related_name='measurements',
    )

    client_capture_id = models.UUIDField()
    session_id = models.UUIDField()

    schema_version = models.PositiveIntegerField(default=1)

    # Datas
    captured_at = models.DateTimeField()
    created_at = models.DateTimeField(auto_now_add=True)

    # Pose
    yaw = models.FloatField()
    pitch = models.FloatField()
    roll = models.FloatField()

    # Expressão
    smiling_probability = models.FloatField()
    left_eye_open_probability = models.FloatField()
    right_eye_open_probability = models.FloatField()

    # Proporções faciais
    height_to_width_ratio = models.FloatField()
    forehead_to_face_width_ratio = models.FloatField()
    jaw_to_face_width_ratio = models.FloatField()
    face_width_to_eye_distance_ratio = models.FloatField()

    # Estruturas geométricas
    landmarks = models.JSONField(default=dict)
    contours = models.JSONField(default=dict)

    # Metadados da captura e do dispositivo
    app_metadata = models.JSONField(default=dict)
    capture_metadata = models.JSONField(default=dict)
    session_metadata = models.JSONField(default=dict)

    class Meta:
        ordering = ["-captured_at"]
        constraints = [
            models.UniqueConstraint(
                fields=["user", "client_capture_id"],
                name="unique_user_capture",
            )
        ]
        indexes = [
            models.Index(fields=["user", "-captured_at"]),
        ]

    def __str__(self):
        return f"Measurement {self.client_capture_id}"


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
    measurement = models.ForeignKey(Measurement, on_delete=models.CASCADE) #medição
    recommended_format = models.ForeignKey(Format, on_delete=models.CASCADE) #formato de armação recomendado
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