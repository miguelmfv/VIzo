from rest_framework import serializers

from vizo_app.models import EyeglassFrame, Format
from vizo_app.serializers.formatSerializer import FormatSerializer


class EyeglassFrameSerializer(serializers.ModelSerializer):
    format = FormatSerializer(read_only=True) # coleta o format

    # Escrita: recebe apenas o id do Format. `source='format'` faz esse campo
    # popular o mesmo atributo do model na hora de salvar.
    format_id = serializers.PrimaryKeyRelatedField(
        queryset=Format.objects.all(), source='format', write_only=True
    )

    class Meta:
        model = EyeglassFrame
        fields = [
            'id', 'name', 'format', 'format_id',
            'bridge', 'horizontal', 'vertical',
        ]
