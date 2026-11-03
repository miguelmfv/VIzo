from rest_framework import serializers

from vizo_app.models import Measurement

class PoseSerializer(serializers.Serializer):
    yaw = serializers.FloatField()
    pitch = serializers.FloatField()
    roll = serializers.FloatField()


class ExpressionSerializer(serializers.Serializer):
    smiling_probability = serializers.FloatField(min_value=0, max_value=1)
    left_eye_open_probability = serializers.FloatField(min_value=0, max_value=1)
    right_eye_open_probability = serializers.FloatField(min_value=0, max_value=1)


class RatiosSerializer(serializers.Serializer):
    height_to_width_ratio = serializers.FloatField()
    forehead_to_face_width_ratio = serializers.FloatField()
    jaw_to_face_width_ratio = serializers.FloatField()
    face_width_to_eye_distance_ratio = serializers.FloatField()


class MeasurementSerializer(serializers.ModelSerializer):
    pose = PoseSerializer(write_only=True)
    expression = ExpressionSerializer(write_only=True)
    ratios = RatiosSerializer(write_only=True)
    session = serializers.DictField(write_only=True)

    class Meta:
        model = Measurement
        fields = [
            "id",
            "client_capture_id",
            "session_id",
            "session",
            "schema_version",
            "captured_at",
            "created_at",

            "pose",
            "expression",
            "ratios",

            "yaw",
            "pitch",
            "roll",

            "smiling_probability",
            "left_eye_open_probability",
            "right_eye_open_probability",

            "height_to_width_ratio",
            "forehead_to_face_width_ratio",
            "jaw_to_face_width_ratio",
            "face_width_to_eye_distance_ratio",

            "landmarks",
            "contours",
        ]

        read_only_fields = [
            "id",
            "session_id",
            "created_at",
            "yaw",
            "pitch",
            "roll",
            "smiling_probability",
            "left_eye_open_probability",
            "right_eye_open_probability",
            "height_to_width_ratio",
            "forehead_to_face_width_ratio",
            "jaw_to_face_width_ratio",
            "face_width_to_eye_distance_ratio",
            "landmarks",
            "contours",
        ]


    def create(self, validated_data):

        user = self.context["request"].user

        # Extrai os objetos aninhados
        pose = validated_data.pop("pose")
        expression = validated_data.pop("expression")
        ratios = validated_data.pop("ratios")
        session = validated_data.pop("session")

        # Recupera os dados originais do payload
        payload = self.initial_data

        measurement, created_at = Measurement.objects.get_or_create(
            user=user,
            client_capture_id=validated_data["client_capture_id"],
            defaults={
                "session_id": session["session_id"],
                "schema_version": validated_data["schema_version"],
                "captured_at": validated_data["captured_at"],

                "yaw": pose["yaw"],
                "pitch": pose["pitch"],
                "roll": pose["roll"],

                **expression,
                **ratios,

                "landmarks": payload["landmarks"],
                "contours": payload["contours"],

                "app_metadata": payload["app"],
                "capture_metadata": payload["capture"],
                "session_metadata": payload["session"],
            }
        )

        self.created = created_at
        return measurement