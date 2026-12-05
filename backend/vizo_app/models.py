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

    #: Os formatos de **rosto** que esta coluna pode conter. São **6**, e não
    #: os 5 que o modelo atual prevê, porque a coluna guarda dado de **dois
    #: modelos diferentes**.
    #:
    #: Os 5 primeiros são os do artefato em uso (o da rotulagem manual):
    #: `coracao`, `losango`, `oval`, `quadrado`, `redondo`. Declarados aqui, e
    #: não importados de `vizo_rosto`, porque o model não deve depender da
    #: presença do pacote de análise para que a migração e o admin funcionem —
    #: e por isso esta lista precisa ser mantida à mão quando o artefato troca.
    #:
    #: `diamante` é **histórico** e o modelo atual não o produz. Ele ficou de
    #: linhas gravadas pelo artefato anterior, cujo vocabulário tinha
    #: `diamante` onde hoje há `losango` — mesmo formato, outro nome. Há linha
    #: no banco com esse valor, então tirá-lo daqui faria o model declarar um
    #: vocabulário que o próprio dado dele viola, e a linha apareceria crua no
    #: admin. Entra como legado, não como opção: nada novo deve ser gravado
    #: com ele.
    #:
    #: Isto é rótulo e documentação, não restrição: `choices` não vira
    #: constraint no banco, e `Recommendation.objects.create()` não roda
    #: `full_clean()`. Um valor fora desta lista seria gravado sem erro.
    FACE_SHAPE_CHOICES = [
        ("coracao", "Coração"),
        ("losango", "Losango"),
        ("oval", "Oval"),
        ("quadrado", "Quadrado"),
        ("redondo", "Redondo"),
        ("diamante", "Diamante (legado)"),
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
    # `{"posicao": int, "formato": str}` (D-62). São **3** entradas (D-84), e
    # não um tamanho que dependa do formato de rosto: o backend não passa
    # `n_recomendados`, então vale o `N_RECOMENDADOS_PADRAO` do pacote, cortado
    # por `min(n_recomendados, classes do artefato)`. O complemento que o app
    # exibe como "não combinam" tem, por consequência, 4 formatos.
    #
    # `coracao` **pode** aparecer aqui. Ele é uma das 7 classes que o
    # classificador de armação ranqueia (D-81) e nada o filtra no caminho do
    # contrato. O que valia antes era D-44, sobre a tabela de visagismo, que
    # D-79 tirou do caminho de execução. Não quebra a gravação: a migração
    # 0008 semeia as 7 linhas de `Format`, `coracao` inclusive, então
    # `_resolver_format` resolve sem 500.
    frame_ranking = models.JSONField(default=list, blank=True)

    # A ressalva que viaja junto da recomendação. Desde D-79 ela é **montada**
    # por `montar_aviso()` a partir do artefato em uso, e não é constante: diz
    # que o ranking vem de dois classificadores em sequência, cita as acurácias
    # medidas daquele `.joblib` (0,23 contra 0,24 de responder sempre o formato
    # mais comum do catálogo; 0,60 de acerto numa lista de três contra 0,68 de
    # uma lista fixa), registra que este trabalho não encontrou relação
    # estatisticamente detectável entre formato de rosto e formato de armação
    # (teste de permutação, p = 0,176) e pede que a lista seja tratada como
    # sugestão, não como medida.
    #
    # Armazenar, em vez de renderizar na leitura, é o ponto de D-63: os números
    # são os do artefato que produziu **esta** linha. Um `.joblib` retreinado
    # monta outro aviso, e uma recomendação antiga exibindo os números novos
    # seria afirmação falsa de procedência.
    advisory = models.TextField(blank=True, default="")

    # Versao do que produziu este ranking. D-68, decisao provisoria do Maestro,
    # ainda aberta com o autor: manter a coluna reservada ou derruba-la.
    #
    # O nome fala de "regras" por heranca da rodada 3, quando o ranking vinha
    # de uma tabela de visagismo. D-79 tirou essa tabela do caminho de
    # execucao: hoje o ranking vem de um classificador, e o que precisa de
    # versao e o **artefato** -- qual .joblib ranqueou esta linha.
    #
    # Por que ela nao e `versao_contrato`: aquela versiona a FORMA do
    # dicionario, que quebra alto (KeyError) se mudar, e por isso foi de 1 para
    # 2 quando a forma mudou. O que muda sem a forma mudar e o artefato: um
    # .joblib retreinado produz outro ranking com `versao_contrato` igual a 2.
    # Sem esta coluna, recomendacoes de antes e de depois de um retreino ficam
    # indistinguiveis no banco, e e exatamente isso que se vai querer separar
    # na defesa.
    #
    # NULA por enquanto, e o motivo e **ausencia de transporte**. O artefato
    # carrega a propria procedencia dentro de si (o dict `procedencia`: csv,
    # linhas, grupos, folds, seed, treinado_em, versoes de sklearn e de python,
    # decisoes, modelo escolhido), mas nada disso atravessa o contrato: o
    # dicionario tem 5 chaves e nenhuma delas transporta este valor. Nao e uma
    # constante que falta do outro lado -- ela existe e esta no .joblib; nao ha
    # por onde o valor chegar. Esta coluna e um **lugar reservado**, esperando
    # um contrato aditivo que o transporte.
    #
    # Texto, e nao inteiro, de proposito: um contador que alguem tem de lembrar
    # de incrementar dessincroniza no primeiro retreino, e coluna de versao que
    # mente e pior que coluna nula. 64 caracteres cabem um sha256 hexadecimal
    # inteiro, que e o formato plausivel para identificar um artefato -- mas
    # nada disso esta decidido, e esta tarefa nao decidiu.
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