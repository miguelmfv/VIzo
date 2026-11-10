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


class SessionSerializer(serializers.Serializer):
    """
    Telemetria da sessão de captura. Só `session_id` é obrigatório, porque é
    o único campo que vai para coluna própria; o objeto inteiro é preservado
    em `session_metadata`, então campos extras são aceitos de propósito.
    """

    session_id = serializers.UUIDField()


class MeasurementSerializer(serializers.ModelSerializer):
    pose = PoseSerializer(write_only=True)
    expression = ExpressionSerializer(write_only=True)
    ratios = RatiosSerializer(write_only=True)

    # `session` chega como objeto aninhado e é gravado duas vezes: o
    # `session_id` em coluna própria e o objeto cru em `session_metadata`.
    session = serializers.DictField(write_only=True)

    # `app` e `capture` não são campos do model: alimentam `app_metadata` e
    # `capture_metadata`. Declarados aqui para que a ausência deles vire 400
    # na validação do DRF, em vez de KeyError -> 500 dentro do `create`.
    app = serializers.DictField(write_only=True)
    capture = serializers.DictField(write_only=True)

    # landmarks/contours saíram de read_only_fields pelo mesmo motivo: eram
    # lidos de `self.initial_data` (dados crus) com indexação direta.
    landmarks = serializers.DictField()
    contours = serializers.DictField()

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
            "app",
            "capture",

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
        ]

    def validate_session(self, value):
        """`session_id` é o único campo de `session` que precisa ser válido."""
        nested = SessionSerializer(data=value)
        nested.is_valid(raise_exception=True)
        return value

    def create(self, validated_data):
        user = self.context["request"].user

        # Extrai os objetos aninhados
        pose = validated_data.pop("pose")
        expression = validated_data.pop("expression")
        ratios = validated_data.pop("ratios")
        session = validated_data.pop("session")
        app = validated_data.pop("app")
        capture = validated_data.pop("capture")

        measurement, created = Measurement.objects.get_or_create(
            user=user,
            client_capture_id=validated_data["client_capture_id"],
            defaults={
                "session_id": session["session_id"],
                # `schema_version` tem default no model, logo o DRF o marca
                # como nao obrigatorio e ele pode nao estar em validated_data.
                "schema_version": validated_data.get("schema_version", 1),
                "captured_at": validated_data["captured_at"],

                "yaw": pose["yaw"],
                "pitch": pose["pitch"],
                "roll": pose["roll"],

                **expression,
                **ratios,

                "landmarks": validated_data["landmarks"],
                "contours": validated_data["contours"],

                "app_metadata": app,
                "capture_metadata": capture,
                "session_metadata": session,
            }
        )

        self.created = created
        return measurement
