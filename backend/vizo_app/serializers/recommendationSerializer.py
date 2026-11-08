from rest_framework import serializers

from vizo_app.models import Recommendation, EyeglassFrame
from vizo_app.serializers.formatSerializer import FormatSerializer
from vizo_app.serializers.eyeglassFrameSerializer import EyeglassFrameSerializer
from vizo_app.serializers.measurementSerializer import MeasurementSerializer


class RecommendationSerializer(serializers.ModelSerializer):
    """Serializer de leitura. Usado em list/retrieve — expõe format e frames
    já resolvidos, sem o cliente precisar de chamadas extras."""

    recommended_format = FormatSerializer(read_only=True)
    recommended_frames = EyeglassFrameSerializer(many=True, read_only=True)
    measurement = MeasurementSerializer(read_only=True)

    class Meta:
        model = Recommendation
        fields = [
            'id', 'recommendation_uuid', 'measurement',
            'recommended_format', 'recommended_frames',
        ]


class RecommendationCreateSerializer(serializers.ModelSerializer):
    """Serializer de escrita. Usado exclusivamente pelo serviço interno do
    algoritmo de decisão (ver permissions/HasRecommendationServiceToken)."""

    recommended_frames = serializers.PrimaryKeyRelatedField(
        many=True, queryset=EyeglassFrame.objects.all()
    )

    class Meta:
        model = Recommendation
        fields = ['measurement', 'recommended_format', 'recommended_frames']

    def create(self, validated_data):
        frames = validated_data.pop('recommended_frames')
        recommendation = Recommendation.objects.create(**validated_data)
        # Frames (tabela through) não tem campos extras obrigatórios além
        # das duas FKs, então .set() funciona normalmente aqui — o Django
        # cria as linhas na tabela intermediária por baixo dos panos.
        recommendation.recommended_frames.set(frames)
        return recommendation