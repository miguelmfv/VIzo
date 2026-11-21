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
    """Resultado do algoritmo recomendador para uma medição.

    Dois vocabulários diferentes convivem neste model e **não podem ser
    confundidos** (por isso D-58 escolheu `CharField` para o rosto, em vez de
    uma FK para `Format`):

    - `face_shape` guarda **formato de rosto**, um dos 4 de
      `FACE_SHAPE_CHOICES` (`diamante`, `oval`, `quadrado`, `redondo`);
    - `frame_ranking` e `recommended_format` guardam **formato de armação**,
      um dos 7 do dataset (`quadrado`, `retangular`, `redondo`, `ovalado`,
      `gatinho`, `aviador`, `coracao`).

    `quadrado` e `redondo` existem nos dois vocabulários com significados
    distintos. Um `face_shape == "redondo"` não tem relação nenhuma com um
    `Format(name="redondo")`.

    Nenhum campo guarda probabilidade, confiança ou margem (D-66): a saída do
    recomendador é um único formato de rosto e um ranking, sem número algum.
    """

    #: Os 4 formatos de **rosto** que o modelo do `vizo_rosto` prevê.
    #: Espelha `vizo_rosto.visagismo.FORMATOS_ROSTO`; declarado aqui, e não
    #: importado, porque o model não deve depender da presença do pacote de
    #: análise para que a migração e o admin funcionem.
    FACE_SHAPE_CHOICES = [
        ("diamante", "Diamante"),
        ("oval", "Oval"),
        ("quadrado", "Quadrado"),
        ("redondo", "Redondo"),
    ]

    recommendation_uuid = models.UUIDField(default=uuid.uuid4, editable=False, unique=True)
    created_at = models.DateTimeField(auto_now_add=True)
    measurement = models.ForeignKey(Measurement, on_delete=models.CASCADE) #medição
    recommended_format = models.ForeignKey(Format, on_delete=models.CASCADE) #formato de armação recomendado
    recommended_frames = models.ManyToManyField(EyeglassFrame, through='frames')

    # Formato de rosto estimado (D-58). Parte **descritiva**: vem de um modelo
    # aprendido. Em branco nas Recommendation criadas antes desta migração e
    # nas que venham por um caminho que não seja o recomendador.
    face_shape = models.CharField(
        max_length=20,
        choices=FACE_SHAPE_CHOICES,
        blank=True,
        default="",
    )

    # Ranking de formatos de armação (D-59), lista ordenada de objetos
    # `{"posicao": int, "formato": str}` (D-62). Tamanho **variável**, de 3 a 6
    # entradas conforme o formato de rosto: não assuma 7 nem tamanho fixo.
    # `coracao` nunca aparece aqui, porque nenhuma fonte o recomenda (D-44).
    frame_ranking = models.JSONField(default=list, blank=True)

    # O aviso de que a tabela de visagismo é rascunho e de que este trabalho
    # não encontrou relação rosto->armação (p = 0,176). Viaja junto da
    # recomendação e é armazenado de propósito (D-63), para que a ressalva não
    # fique só no código-fonte do pacote de análise.
    advisory = models.TextField(blank=True, default="")

    # Versao da TABELA DE REGRAS de visagismo que produziu este ranking.
    # D-68, decisao provisoria do Maestro, pendente com o autor.
    #
    # Por que ela nao e `versao_contrato`: aquela versiona a FORMA do
    # dicionario, que quebra alto (KeyError) se mudar. O que vai mudar de
    # verdade e o CONTEUDO -- quando o autor revisar a tabela de visagismo
    # (D-44 preve), o ranking gravado muda e `versao_contrato` continua 1. Sem
    # esta coluna, recomendacoes de antes e de depois da revisao ficariam
    # indistinguiveis no banco, e e exatamente isso que se vai querer separar
    # na defesa.
    #
    # NULO por enquanto, e o motivo e **ausencia de transporte**: o unico canal
    # entre o pacote de analise e o backend e o dicionario do contrato (secao
    # 4), e esse dicionario nao tem campo para carregar este valor. Nao e uma
    # constante que falta do outro lado -- mesmo que ela existisse, nao haveria
    # por onde o valor chegar. Esta coluna e um **lugar reservado**, esperando
    # um contrato v2 aditivo que o transporte.
    #
    # Texto, e nao inteiro, de proposito: o valor vai ser derivado de um hash
    # do conteudo da tabela de regras (sha256), nao um numero incrementado a
    # mao -- um contador que alguem tem de lembrar de incrementar dessincroniza
    # na primeira revisao, e coluna de versao que mente e pior que coluna nula.
    # 64 caracteres cabem um sha256 hexadecimal inteiro, mesmo nao truncado.
    #
    # NULL aqui significa "nao se sabe", e e distinto de uma string vazia.
    rules_version = models.CharField(max_length=64, null=True, blank=True, default=None)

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