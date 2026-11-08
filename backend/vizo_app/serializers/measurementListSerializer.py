from rest_framework import serializers

from vizo_app.models import Measurement


class MeasurementListSerializer(serializers.ModelSerializer):
    user_name = serializers.SerializerMethodField()

    class Meta:
        model = Measurement
        fields = [
            "client_capture_id",
            "user_name",
            "captured_at",
        ]
        read_only_fields = fields

    def get_user_name(self, obj):
        user = obj.user
        return user.get_full_name() or user.get_username()