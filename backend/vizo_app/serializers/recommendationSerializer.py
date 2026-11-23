from rest_framework import serializers

from vizo_app.models import Recommendation, EyeglassFrame
from vizo_app.serializers.formatSerializer import FormatSerializer
from vizo_app.serializers.eyeglassFrameSerializer import EyeglassFrameSerializer
from vizo_app.serializers.measurementSerializer import MeasurementSerializer


class RecommendationSerializer(serializers.ModelSerializer):
    """Serializer de leitura. Usado em list/retrieve — expõe format e frames
    já resolvidos, sem o cliente precisar de chamadas extras.

    `face_shape` e `frame_ranking` são **vocabulários diferentes** e não devem
    ser lidos como um só (ver a docstring do model):

    - `face_shape` é formato de **rosto**, um dos 4;
    - `frame_ranking` é formato de **armação**, lista ordenada de
      `{"posicao", "formato"}`, com **3** entradas (D-84). Não são as 7: quem
      consumir isto não pode assumir que o ranking traz o dataset inteiro, nem
      que o tamanho é decidido aqui — ele vem do pacote de análise.

    Nenhum campo traz probabilidade, confiança ou margem (D-66).
    """

    recommended_format = FormatSerializer(read_only=True)
    recommended_frames = EyeglassFrameSerializer(many=True, read_only=True)
    measurement = MeasurementSerializer(read_only=True)

    class Meta:
        model = Recommendation
        fields = [
            'id', 'recommendation_uuid', 'created_at', 'measurement',
            'face_shape', 'frame_ranking', 'advisory', 'rules_version',
            'recommended_format', 'recommended_frames',
        ]
        read_only_fields = [
            'id', 'recommendation_uuid', 'created_at',
            'face_shape', 'frame_ranking', 'advisory', 'rules_version',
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