from rest_framework import serializers

from vizo_app.models import EyeglassFrame, Format
from vizo_app.serializers.formatSerializer import FormatSerializer


class EyeglassFrameSerializer(serializers.ModelSerializer):
    # Leitura: retorna o objeto Format completo (id + name), mais útil para o mobile
    # renderizar sem precisar de uma segunda chamada.
    format = FormatSerializer(read_only=True)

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
        # bridge/horizontal/vertical são null=True no model mas blank=False
        # (padrão). Sem isso, o DRF exigiria os três campos em todo POST/PUT,
        # mesmo eles podendo ser nulos no banco. Explicitando aqui até que o
        # model seja ajustado com blank=True.
        extra_kwargs = {
            'bridge': {'required': False, 'allow_null': True},
            'horizontal': {'required': False, 'allow_null': True},
            'vertical': {'required': False, 'allow_null': True},
        }
