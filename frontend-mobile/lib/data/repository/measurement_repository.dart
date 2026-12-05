// lib/data/repository/measurement_repository.dart
//
// Contrato entre o ViewModel e a origem dos dados (API Django).
//
// Cada método espelha um serializer do backend, e isso é deliberado — foi
// justamente a divergência entre model e serializer que mantinha este arquivo
// sem funcionar:
//
//   createMeasurement     -> POST /api/v1/measurement/     (MeasurementSerializer)
//   getMeasurements       -> GET  /api/v1/measurement/     (MeasurementListSerializer)
//   getMeasurementDetail  -> GET  /api/v1/measurement/?uuid=...  (MeasurementSerializer)
//
// O model `MeasurementDetail` descreve uma RECOMMENDATION e NÃO é usado aqui:
// nenhum dos três endpoints devolve `recommendation_uuid` /
// `recommended_format`. Ele continua no projeto, intacto, para quando o
// serviço de recomendação existir.

import 'package:face_app/features/measurements/capture_payload.dart';

import '../../core/network/api_client.dart';
import '../../core/network/api_endpoints.dart';
import '../../core/network/api_exception.dart';
import '../models/measurement_detail.dart';
import '../models/recommendation.dart';
import '../models/measurement_summary.dart';

abstract class MeasurementRepository {
  /// Histórico do titular autenticado. Cada item traz, além de id, nome e
  /// data, o par (formato de rosto, formato de armação) já resolvido pelo
  /// backend — ou os dois nulos, quando não há recomendação utilizável.
  Future<List<MeasurementSummary>> getMeasurements();

  /// Medição completa, buscada pelo `client_capture_id`.
  Future<Measurement> getMeasurementDetail(String clientCaptureId);

  /// Recomendacao da medicao, buscada pelo mesmo `client_capture_id`.
  ///
  /// Devolve `null` quando NAO EXISTE recomendacao para aquela medicao.
  ///
  /// Quem chama tem de tratar `null` e tambem a EXCECAO: hoje o backend
  /// responde **500** para medicao sem recomendacao, e nao 404 nem lista
  /// vazia. O `get_queryset` do `RecommendationMeasurementViewSet` devolve um
  /// `Response` do DRF de dentro do metodo quando o queryset esta vazio, e
  /// entao o `list()` chama `filter_queryset()` nesse `Response` e estoura.
  /// Isto esta registrado como divida de backend e NAO foi consertado aqui
  /// (territorio de outro agente, e o arquivo tem pendencia com o autor).
  ///
  /// O repositorio nao esconde a falha: ele relata a verdade e lanca. Quem
  /// decide degradar e o ViewModel (D-75), porque a tela de medicao nao pode
  /// quebrar so porque a recomendacao nao existe -- e isso continua valendo
  /// depois de o bug do 500 ser consertado.
  Future<Recommendation?> getRecommendation(String clientCaptureId);

  /// Envia a captura.
  ///
  /// Decisão D-2: o app trata apenas sucesso/erro e IGNORA o corpo da
  /// resposta, então o retorno é `Future<void>`. Sucesso = o future
  /// completa; falha = lança [ApiException], com a mensagem de usuário já
  /// pronta em `ApiFailure.userMessage`.
  ///
  /// 201 (captura nova) e 200 (reenvio do mesmo `client_capture_id`, que o
  /// backend resolve por `get_or_create`) são AMBOS sucesso — e, como o Dio
  /// só lança em status de erro, os dois caem naturalmente no mesmo caminho,
  /// sem precisar comparar código de status.
  Future<void> createMeasurement(CapturePayload payload);

  /// Apaga a medicao no servidor. O backend cascateia para a Recommendation
  /// e para as Frames vinculadas.
  ///
  /// `id` e a PK INTEIRA, nao o `client_capture_id`: a rota de detalhe do
  /// `MeasurementViewSet` nao tem `lookup_field`, entao e por PK. O id vem do
  /// `MeasurementSerializer`, isto e, do DETALHE -- o
  /// `MeasurementListSerializer` da home NAO expoe id.
  ///
  /// Lanca `ApiException` em qualquer falha, 404 inclusive. O repositorio nao
  /// decide o que 404 significa para quem usa o app; quem decide e o
  /// ViewModel, como ja acontece com o 500 de `getRecommendation`.
  Future<void> deleteMeasurement(int id);
}

/// Implementação real, usando o `ApiClient` já configurado (Dio + baseUrl
/// via AppConfig, interceptors de log/erro, Bearer via SessionManager).
class ApiMeasurementRepository implements MeasurementRepository {
  final ApiClient apiClient;

  ApiMeasurementRepository({required this.apiClient});

  @override
  Future<List<MeasurementSummary>> getMeasurements() async {
    final data = await apiClient.get(ApiEndpoints.receberMeasurements);
    final rawList = _extractList(data);
    return rawList
        .map((e) => MeasurementSummary.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<Measurement> getMeasurementDetail(String clientCaptureId) async {
    // O uuid vai em `queryParameters`, não concatenado na string do path.
    // A versão anterior montava `?uuid=$uuid/` na mão — com a barra DENTRO
    // do valor — e o backend respondia sempre vazio, porque
    // `uuid.UUID("<uuid>/")` levanta ValueError e o viewset cai em
    // `queryset.none()`. Deixar o Dio montar e escapar a querystring remove
    // a classe de bug, não só este caso.
    final data = await apiClient.get(
      ApiEndpoints.receberMeasurements,
      queryParameters: {ApiEndpoints.filtroUuid: clientCaptureId},
    );

    final rawList = _extractList(data);
    if (rawList.isEmpty) {
      throw const ApiException(
        ApiFailure.unknown,
        details: 'Medição não encontrada.',
      );
    }
    return Measurement.fromJson(rawList.first as Map<String, dynamic>);
  }

  @override
  Future<Recommendation?> getRecommendation(String clientCaptureId) async {
    final data = await apiClient.get(
      ApiEndpoints.receberRecomendacao,
      queryParameters: {ApiEndpoints.filtroUuid: clientCaptureId},
    );

    // Mesmo `_extractList` da busca de medição: a resposta pode vir como
    // lista crua ou no envelope paginado do DRF, que é o formato em uso hoje
    // (`LimitOffsetPagination`, `PAGE_SIZE = 100`, global).
    final rawList = _extractList(data);
    if (rawList.isEmpty) return null;

    final primeiro = rawList.first;
    if (primeiro is! Map<String, dynamic>) return null;

    // Não filtro por `client_capture_id` aqui: o próprio backend filtra por
    // `measurement__client_capture_id`, então a lista só traz recomendação
    // daquela medição. Se vier mais de uma — e pode, porque
    // `Recommendation.measurement` é FK comum e NÃO OneToOne, nada no banco
    // impede duas linhas para a mesma medição — a primeira é a de menor
    // `id`, que é exatamente a que o backend trata como válida na
    // idempotência do POST (`recomendacao_de()` faz `order_by("id").first()`).
    return Recommendation.fromJson(primeiro);
  }


  @override
  Future<void> createMeasurement(CapturePayload payload) async {
    // `apiClient.post` já traduz DioException em ApiException com
    // ApiFailure semântico (timeout, noConnection, unauthorized,
    // validation, server). Nada de tratamento de erro paralelo aqui: o
    // erro sobe como está e o ViewModel decide o que mostrar.
    await apiClient.post(
      ApiEndpoints.enviarMeasurement,
      body: payload.toJson(),
    );
  }

  @override
  Future<void> deleteMeasurement(int id) async {
    // `/api/v1/measurement/<id>/`. A barra final e obrigatoria: o Django
    // responde 301 para a rota sem ela, e redirecionamento em DELETE nao e
    // confiavel entre clientes.
    await apiClient.delete('${ApiEndpoints.deletarMeasurements}$id/');
  }

  /// Normaliza a resposta do backend: pode vir como lista direta (`[...]`)
  /// ou paginada no formato DRF (`{count, next, previous, results: [...]}`),
  /// que é o formato em uso hoje (`LimitOffsetPagination`, `PAGE_SIZE = 100`).
  List<dynamic> _extractList(dynamic data) {
    if (data is List) return data;
    if (data is Map<String, dynamic> && data['results'] is List) {
      return data['results'] as List;
    }
    return const [];
  }
}

/// Dados fake pra testar as telas sem depender do backend
/// (`--dart-define=USE_FAKE_API=true`).
/// `advisory` do backend, COPIADO VERBATIM de `AVISO_RASCUNHO` em
/// `facial_metrics_analisys/src/vizo_rosto/visagismo.py`. Está sem acento
/// porque a origem está sem acento — é texto do servidor, e a fixture mente
/// se "melhorar" o que o servidor manda.
const String _kAdvisoryFixture =
    'Recomendacao baseada em regras de visagismo declaradas, nao aprendidas dos '
    'dados deste projeto. A tabela de regras e um rascunho ainda nao revisado pelo '
    'autor, construida a partir de guias de optometria e de otica que se declaram '
    'orientacao e nao regra. Este trabalho nao encontrou relacao estatisticamente '
    'detectavel entre formato de rosto e a armacao que as pessoas usam (p = 0,176), '
    'portanto esta sugestao e um criterio estetico declarado, nao uma previsao.';

/// JSON cru de recomendação, por `client_capture_id`, para verificar a tela
/// sem backend (`--dart-define=USE_FAKE_API=true`).
///
/// É JSON CRU de propósito, e não objeto `Recommendation` já montado: assim a
/// fixture atravessa o MESMO `Recommendation.fromJson` que o backend real vai
/// atravessar, e o parser fica exercitado em vez de contornado.
///
/// Os rankings abaixo são os das 4 regras de `visagismo.py` — conferidos um a
/// um contra `REGRAS`, inclusive os tamanhos (quadrado 4, redondo 4, oval 6,
/// diamante 3, nunca 7). `coracao` não aparece em nenhum, porque nenhuma
/// fonte o recomenda para formato de rosto algum.
final Map<String, Map<String, dynamic>> _kRecomendacoesFixture = {
  // Rosto quadrado — a regra melhor fundamentada da tabela.
  '94fa4826-52fa-47be-965c-9a7baba63827': {
    'recommendation_uuid': 'f1000000-0000-4000-8000-000000000001',
    'created_at': '2026-11-21T01:00:00Z',
    'face_shape': 'quadrado',
    'frame_ranking': [
      {'posicao': 1, 'formato': 'redondo'},
      {'posicao': 2, 'formato': 'ovalado'},
      {'posicao': 3, 'formato': 'aviador'},
      {'posicao': 4, 'formato': 'gatinho'},
    ],
    'advisory': _kAdvisoryFixture,
    'rules_version': null,
    'recommended_format': {'id': 3, 'name': 'redondo'},
    'recommended_frames': <dynamic>[],
  },
  // Rosto redondo. O ranking vem DESORDENADO aqui de propósito, para provar
  // que a tela ordena por `posicao` e não pela ordem de chegada.
  'c1b2a3d4-52fa-47be-965c-9a7baba63827': {
    'recommendation_uuid': 'f1000000-0000-4000-8000-000000000002',
    'created_at': '2026-11-20T22:00:00Z',
    'face_shape': 'redondo',
    'frame_ranking': [
      {'posicao': 3, 'formato': 'gatinho'},
      {'posicao': 1, 'formato': 'retangular'},
      {'posicao': 4, 'formato': 'ovalado'},
      {'posicao': 2, 'formato': 'quadrado'},
    ],
    'advisory': _kAdvisoryFixture,
    'rules_version': null,
    'recommended_format': {'id': 1, 'name': 'retangular'},
    'recommended_frames': <dynamic>[],
  },
  // Rosto oval — o ranking MAIS LONGO, 6 entradas.
  '0a000000-0000-4000-8000-00000000000a': {
    'recommendation_uuid': 'f1000000-0000-4000-8000-000000000003',
    'created_at': '2026-11-20T20:00:00Z',
    'face_shape': 'oval',
    'frame_ranking': [
      {'posicao': 1, 'formato': 'quadrado'},
      {'posicao': 2, 'formato': 'retangular'},
      {'posicao': 3, 'formato': 'gatinho'},
      {'posicao': 4, 'formato': 'aviador'},
      {'posicao': 5, 'formato': 'ovalado'},
      {'posicao': 6, 'formato': 'redondo'},
    ],
    'advisory': _kAdvisoryFixture,
    'rules_version': null,
    'recommended_format': {'id': 2, 'name': 'quadrado'},
    'recommended_frames': <dynamic>[],
  },
  // Rosto diamante — o ranking MAIS CURTO, 3 entradas, e o caso frágil da
  // tabela: a fonte mais crível (F1) não cobre rosto diamante.
  '0b000000-0000-4000-8000-00000000000b': {
    'recommendation_uuid': 'f1000000-0000-4000-8000-000000000004',
    'created_at': '2026-11-20T18:00:00Z',
    'face_shape': 'diamante',
    'frame_ranking': [
      {'posicao': 1, 'formato': 'ovalado'},
      {'posicao': 2, 'formato': 'gatinho'},
      {'posicao': 3, 'formato': 'retangular'},
    ],
    'advisory': _kAdvisoryFixture,
    'rules_version': null,
    'recommended_format': {'id': 4, 'name': 'ovalado'},
    'recommended_frames': <dynamic>[],
  },
  // Recommendation que EXISTE e não tem conteúdo utilizável: `face_shape`
  // vazio e `frame_ranking` vazio. NÃO é hipótese — há duas linhas assim no
  // banco real (18/09 e 08/11), criadas por um caminho que não é o
  // recomendador. A tela tem de manter 'ainda não calculado' e NÃO mostrar o
  // botão (D-75).
  '0c000000-0000-4000-8000-00000000000c': {
    'recommendation_uuid': 'f1000000-0000-4000-8000-000000000005',
    'created_at': '2026-09-18T12:00:00Z',
    'face_shape': '',
    'frame_ranking': <dynamic>[],
    'advisory': '',
    'rules_version': null,
    'recommended_format': {'id': 3, 'name': 'redondo'},
    'recommended_frames': <dynamic>[],
  },
};

/// Porta a regra do `MeasurementListSerializer` para o mock: o resumo que o
/// card do histórico recebe é DERIVADO da mesma fixture de recomendação que a
/// tela de detalhe vai abrir, em vez de transcrito à mão. Transcrição
/// envelhece sem avisar — mexer num ranking e esquecer o card produziria um
/// mock que se contradiz, e o histórico existe justamente para servir de
/// índice na verificação.
///
/// Duas regras do backend que NÃO são óbvias e estão reproduzidas aqui:
///
///  - `top_frame_format` é o `formato` da entrada de `posicao` 1, procurada
///    pelo VALOR do campo. Não é `recommended_format`, que é outro campo e
///    pode divergir, nem o elemento `[0]` da lista, que não é garantido.
///  - Os dois campos são TUDO OU NADA (D-75): faltando qualquer um, vão nulos
///    juntos. "rosto quadrado · armação a definir" afirmaria que houve
///    recomendação e esconderia que metade dela não existe.
MeasurementSummary _resumoDaFixture({
  required String clientCaptureId,
  required String userName,
  required DateTime capturedAt,
}) {
  final recomendacao = _kRecomendacoesFixture[clientCaptureId];
  final faceShape = _textoNaoVazio(recomendacao?['face_shape']);
  final topFrameFormat =
      _formatoDaPrimeiraPosicao(recomendacao?['frame_ranking']);
  final completo = faceShape != null && topFrameFormat != null;

  return MeasurementSummary(
    clientCaptureId: clientCaptureId,
    userName: userName,
    capturedAt: capturedAt,
    faceShape: completo ? faceShape : null,
    topFrameFormat: completo ? topFrameFormat : null,
  );
}

String? _textoNaoVazio(dynamic valor) {
  if (valor is! String) return null;
  final limpo = valor.trim();
  return limpo.isEmpty ? null : limpo;
}

String? _formatoDaPrimeiraPosicao(dynamic frameRanking) {
  if (frameRanking is! List) return null;
  for (final entrada in frameRanking) {
    if (entrada is! Map) continue;
    if (entrada['posicao'] != 1) continue;
    return _textoNaoVazio(entrada['formato']);
  }
  return null;
}

/// Medição cuja busca de recomendação FALHA, para exercitar o caminho do erro.
///
/// Hoje o backend responde **500** para medição sem recomendação (o
/// `get_queryset` devolve um `Response` de dentro do método e o `list()`
/// estoura em cima dele). A tela tem de degradar em silêncio, igual ao caso
/// de não existir recomendação — e não mostrar erro nem quebrar a medição.
const String _kUuidQueFalha = '0d000000-0000-4000-8000-00000000000d';

/// PK INTEIRA de cada fixture.
///
/// Existe porque a rota de exclusao e por PK (`DELETE /measurement/<id>/`) e o
/// mock precisava de um id ESTAVEL por medicao para apagar a certa. Antes
/// `_buildFake` devolvia `id: 2` para qualquer `client_capture_id`, o que
/// bastava para desenhar a tela e nao basta para apagar.
///
/// Os numeros sao arbitrarios e locais; nao correspondem ao banco real.
const Map<String, int> _kIdDaFixture = {
  '94fa4826-52fa-47be-965c-9a7baba63827': 101,
  'c1b2a3d4-52fa-47be-965c-9a7baba63827': 102,
  '0a000000-0000-4000-8000-00000000000a': 103,
  '0b000000-0000-4000-8000-00000000000b': 104,
  '0c000000-0000-4000-8000-00000000000c': 105,
  _kUuidQueFalha: 106,
};

class MockMeasurementRepository implements MeasurementRepository {
  /// Ids das medicoes apagadas nesta execucao. Some quando o app fecha -- e
  /// mock, nao banco, igual ao `_sent`.
  final Set<int> _apagadas = {};

  /// Id das capturas enviadas durante a execucao. As fixtures tem o seu em
  /// [_kIdDaFixture]; estas nascem agora e precisam de um id novo.
  final Map<String, int> _idDoEnviado = {};
  int _proximoId = 200;

  int? _idDe(String clientCaptureId) =>
      _kIdDaFixture[clientCaptureId] ?? _idDoEnviado[clientCaptureId];
  /// Capturas "enviadas" nesta execução, para que o envio tenha efeito
  /// visível no histórico e o fluxo completo possa ser demonstrado sem
  /// backend. Some quando o app fecha — é mock, não banco.
  final List<MeasurementSummary> _sent = [];

  Measurement _buildFake(String clientCaptureId) {
    final now = DateTime.now();
    return Measurement(
      id: _idDe(clientCaptureId) ?? 0,
      clientCaptureId: clientCaptureId,
      sessionId: '23774ead-b1cf-410f-8c38-1098bda7c44b',
      schemaVersion: 2,
      capturedAt: now.subtract(const Duration(minutes: 12)),
      createdAt: now,
      yaw: 0.59,
      pitch: 1.89,
      roll: -0.99,
      smilingProbability: 0.007,
      leftEyeOpenProbability: 0.994,
      rightEyeOpenProbability: 0.994,
      // Razões DERIVADAS dos pontos abaixo, pelo mesmo algoritmo de
      // FaceMetricsCalculator (largura e altura pelo bbox do contorno
      // facial; testa a 20% e mandíbula a 80% da altura, por intersecção de
      // reta horizontal com as arestas; distância entre olhos pelos
      // landmarks leftEye/rightEye). Largura 379, altura 462, olhos 174.
      //
      // SE OS PONTOS MUDAREM, ESTES QUATRO NUMEROS TÊM DE SER RECALCULADOS:
      // antes eles eram os do payload sintético e contradiziam o desenho na
      // própria tela, porque "mostrar mais" lista as métricas logo abaixo
      // do gráfico que elas deveriam descrever.
      heightToWidthRatio: 1.2190,
      foreheadToFaceWidthRatio: 0.9617,
      jawToFaceWidthRatio: 0.7363,
      faceWidthToEyeDistanceRatio: 2.1780,
      // Pontos da FORMA MÉDIA dos 313 rostos reais do dataset do TCC,
      // de contexto/desenvolvimento/dados/forma-media-313-rostos.json
      // (gerado por dados/gerar_forma_media.py, quadro 480x640).
      //
      // Antes isto vinha de backend/exemplos/payload_measurement_v2.json,
      // cujo contorno facial é SINTÉTICO: 0,45% de desvio de uma elipse
      // perfeita. Com aquele dado o app desenhava um oval perfeito mesmo
      // com o renderizador já corrigido — que é justamente a reclamação
      // que esta rodada veio resolver.
      //
      // É um AGREGADO de 313 pessoas, não a geometria facial de ninguém:
      // copiar o rosto de um indivíduo do dataset de pesquisa para dentro
      // do código-fonte do app seria dado pessoal sem necessidade.
      landmarks: const {
        'leftEye': FaceContourPoint(x: 153, y: 243),
        'rightEye': FaceContourPoint(x: 327, y: 241),
        'noseBase': FaceContourPoint(x: 241, y: 343),
        'bottomMouth': FaceContourPoint(x: 242, y: 462),
        'leftMouth': FaceContourPoint(x: 168, y: 424),
        'rightMouth': FaceContourPoint(x: 317, y: 422),
        'leftEar': FaceContourPoint(x: 52, y: 296),
        'rightEar': FaceContourPoint(x: 430, y: 290),
        'leftCheek': FaceContourPoint(x: 122, y: 357),
        'rightCheek': FaceContourPoint(x: 361, y: 354),
      },
      contours: const {
        // face (36)
        'face': [
          FaceContourPoint(x: 238, y: 89), FaceContourPoint(x: 271, y: 90),
          FaceContourPoint(x: 331, y: 98), FaceContourPoint(x: 371, y: 113),
          FaceContourPoint(x: 399, y: 139), FaceContourPoint(x: 419, y: 170),
          FaceContourPoint(x: 426, y: 204), FaceContourPoint(x: 429, y: 244),
          FaceContourPoint(x: 429, y: 285), FaceContourPoint(x: 426, y: 327),
          FaceContourPoint(x: 419, y: 369), FaceContourPoint(x: 405, y: 413),
          FaceContourPoint(x: 386, y: 450), FaceContourPoint(x: 366, y: 477),
          FaceContourPoint(x: 343, y: 503), FaceContourPoint(x: 322, y: 521),
          FaceContourPoint(x: 299, y: 536), FaceContourPoint(x: 268, y: 547),
          FaceContourPoint(x: 244, y: 551), FaceContourPoint(x: 219, y: 548),
          FaceContourPoint(x: 187, y: 538), FaceContourPoint(x: 164, y: 523),
          FaceContourPoint(x: 142, y: 505), FaceContourPoint(x: 118, y: 480),
          FaceContourPoint(x: 96, y: 453), FaceContourPoint(x: 76, y: 415),
          FaceContourPoint(x: 62, y: 372), FaceContourPoint(x: 54, y: 329),
          FaceContourPoint(x: 51, y: 288), FaceContourPoint(x: 50, y: 247),
          FaceContourPoint(x: 51, y: 207), FaceContourPoint(x: 59, y: 172),
          FaceContourPoint(x: 78, y: 141), FaceContourPoint(x: 105, y: 115),
          FaceContourPoint(x: 145, y: 99), FaceContourPoint(x: 204, y: 91),
        ],
        // leftEyebrowTop (5)
        'leftEyebrowTop': [
          FaceContourPoint(x: 80, y: 199), FaceContourPoint(x: 96, y: 184),
          FaceContourPoint(x: 123, y: 176), FaceContourPoint(x: 158, y: 178),
          FaceContourPoint(x: 197, y: 183),
        ],
        // leftEyebrowBottom (5)
        'leftEyebrowBottom': [
          FaceContourPoint(x: 90, y: 208), FaceContourPoint(x: 106, y: 197),
          FaceContourPoint(x: 129, y: 192), FaceContourPoint(x: 161, y: 194),
          FaceContourPoint(x: 203, y: 207),
        ],
        // rightEyebrowTop (5)
        'rightEyebrowTop': [
          FaceContourPoint(x: 398, y: 196), FaceContourPoint(x: 381, y: 181),
          FaceContourPoint(x: 354, y: 174), FaceContourPoint(x: 320, y: 177),
          FaceContourPoint(x: 280, y: 182),
        ],
        // rightEyebrowBottom (5)
        'rightEyebrowBottom': [
          FaceContourPoint(x: 388, y: 206), FaceContourPoint(x: 372, y: 194),
          FaceContourPoint(x: 348, y: 190), FaceContourPoint(x: 316, y: 193),
          FaceContourPoint(x: 275, y: 207),
        ],
        // leftEye (16)
        'leftEye': [
          FaceContourPoint(x: 113, y: 242), FaceContourPoint(x: 117, y: 240),
          FaceContourPoint(x: 122, y: 237), FaceContourPoint(x: 131, y: 233),
          FaceContourPoint(x: 146, y: 230), FaceContourPoint(x: 161, y: 231),
          FaceContourPoint(x: 175, y: 236), FaceContourPoint(x: 185, y: 242),
          FaceContourPoint(x: 190, y: 247), FaceContourPoint(x: 186, y: 248),
          FaceContourPoint(x: 179, y: 250), FaceContourPoint(x: 166, y: 253),
          FaceContourPoint(x: 152, y: 254), FaceContourPoint(x: 137, y: 252),
          FaceContourPoint(x: 126, y: 250), FaceContourPoint(x: 119, y: 247),
        ],
        // rightEye (16)
        'rightEye': [
          FaceContourPoint(x: 289, y: 246), FaceContourPoint(x: 294, y: 242),
          FaceContourPoint(x: 304, y: 235), FaceContourPoint(x: 318, y: 230),
          FaceContourPoint(x: 333, y: 229), FaceContourPoint(x: 348, y: 231),
          FaceContourPoint(x: 357, y: 235), FaceContourPoint(x: 363, y: 238),
          FaceContourPoint(x: 367, y: 240), FaceContourPoint(x: 360, y: 245),
          FaceContourPoint(x: 353, y: 248), FaceContourPoint(x: 343, y: 251),
          FaceContourPoint(x: 328, y: 253), FaceContourPoint(x: 314, y: 251),
          FaceContourPoint(x: 301, y: 249), FaceContourPoint(x: 293, y: 247),
        ],
        // noseBridge (2)
        'noseBridge': [
          FaceContourPoint(x: 239, y: 231), FaceContourPoint(x: 240, y: 358),
        ],
        // noseBottom (3)
        'noseBottom': [
          FaceContourPoint(x: 191, y: 364), FaceContourPoint(x: 241, y: 373),
          FaceContourPoint(x: 290, y: 363),
        ],
        // upperLipTop (11)
        'upperLipTop': [
          FaceContourPoint(x: 165, y: 422), FaceContourPoint(x: 171, y: 417),
          FaceContourPoint(x: 182, y: 414), FaceContourPoint(x: 196, y: 410),
          FaceContourPoint(x: 219, y: 406), FaceContourPoint(x: 242, y: 410),
          FaceContourPoint(x: 264, y: 406), FaceContourPoint(x: 287, y: 409),
          FaceContourPoint(x: 302, y: 414), FaceContourPoint(x: 314, y: 416),
          FaceContourPoint(x: 319, y: 421),
        ],
        // upperLipBottom (9)
        'upperLipBottom': [
          FaceContourPoint(x: 175, y: 421), FaceContourPoint(x: 195, y: 421),
          FaceContourPoint(x: 209, y: 423), FaceContourPoint(x: 224, y: 424),
          FaceContourPoint(x: 242, y: 426), FaceContourPoint(x: 260, y: 424),
          FaceContourPoint(x: 275, y: 422), FaceContourPoint(x: 289, y: 421),
          FaceContourPoint(x: 309, y: 420),
        ],
        // lowerLipTop (9)
        'lowerLipTop': [
          FaceContourPoint(x: 299, y: 425), FaceContourPoint(x: 290, y: 428),
          FaceContourPoint(x: 277, y: 431), FaceContourPoint(x: 260, y: 433),
          FaceContourPoint(x: 242, y: 434), FaceContourPoint(x: 224, y: 433),
          FaceContourPoint(x: 208, y: 431), FaceContourPoint(x: 194, y: 428),
          FaceContourPoint(x: 186, y: 426),
        ],
        // lowerLipBottom (9)
        'lowerLipBottom': [
          FaceContourPoint(x: 311, y: 430), FaceContourPoint(x: 299, y: 440),
          FaceContourPoint(x: 284, y: 452), FaceContourPoint(x: 264, y: 459),
          FaceContourPoint(x: 242, y: 461), FaceContourPoint(x: 221, y: 459),
          FaceContourPoint(x: 201, y: 452), FaceContourPoint(x: 185, y: 441),
          FaceContourPoint(x: 174, y: 431),
        ],
        // leftCheek (1)
        'leftCheek': [
          FaceContourPoint(x: 128, y: 355),
        ],
        // rightCheek (1)
        'rightCheek': [
          FaceContourPoint(x: 353, y: 354),
        ],
      },
    );
  }

  @override
  Future<List<MeasurementSummary>> getMeasurements() async {
    await Future.delayed(const Duration(milliseconds: 400));

    final now = DateTime.now();
    final todas = <MeasurementSummary>[
      ..._sent.reversed,
      _resumoDaFixture(
        clientCaptureId: '94fa4826-52fa-47be-965c-9a7baba63827',
        userName: 'Usuário Demo',
        capturedAt: now.subtract(const Duration(minutes: 12)),
      ),
      _resumoDaFixture(
        clientCaptureId: 'c1b2a3d4-52fa-47be-965c-9a7baba63827',
        userName: 'Usuário Demo',
        capturedAt: now.subtract(const Duration(days: 1, hours: 3)),
      ),
      // Cards das fixtures de recomendação. O `userName` diz qual caso cada
      // um é, para que a tela de histórico sirva de índice na verificação:
      // sem isso, seis cards iguais e a única forma de saber em qual se tocou
      // é adivinhar.
      _resumoDaFixture(
        clientCaptureId: '0a000000-0000-4000-8000-00000000000a',
        userName: 'FIXTURE rosto oval (6 armações)',
        capturedAt: now.subtract(const Duration(days: 2)),
      ),
      _resumoDaFixture(
        clientCaptureId: '0b000000-0000-4000-8000-00000000000b',
        userName: 'FIXTURE rosto diamante (3 armações)',
        capturedAt: now.subtract(const Duration(days: 3)),
      ),
      // As duas últimas saem com os dois campos nulos, e é o helper que
      // decide isso a partir da fixture: a de cima tem recomendação vazia e
      // a de baixo nem recomendação tem.
      _resumoDaFixture(
        clientCaptureId: '0c000000-0000-4000-8000-00000000000c',
        userName: 'FIXTURE recomendação vazia (D-75)',
        capturedAt: now.subtract(const Duration(days: 4)),
      ),
      _resumoDaFixture(
        clientCaptureId: _kUuidQueFalha,
        userName: 'FIXTURE erro 500 na recomendação (D-75)',
        capturedAt: now.subtract(const Duration(days: 5)),
      ),
    ];

    // O que foi apagado nesta execucao nao volta na listagem, para que a tela
    // se comporte como com o backend real: voltar do detalhe e nao achar mais
    // o card.
    return todas
        .where((m) => !_apagadas.contains(_idDe(m.clientCaptureId)))
        .toList();
  }

  @override
  Future<Measurement> getMeasurementDetail(String clientCaptureId) async {
    await Future.delayed(const Duration(milliseconds: 400));

    final id = _idDe(clientCaptureId);
    if (id != null && _apagadas.contains(id)) {
      throw const ApiException(
        ApiFailure.unknown,
        statusCode: 404,
        details: 'Fixture: medição apagada nesta execução.',
      );
    }

    return _buildFake(clientCaptureId);
  }

  @override
  Future<void> deleteMeasurement(int id) async {
    await Future.delayed(const Duration(milliseconds: 350));

    final conhecida = _kIdDaFixture.containsValue(id) ||
        _idDoEnviado.containsValue(id);

    // Id que o mock nao conhece, ou ja apagado, responde 404 -- o mesmo que o
    // servidor faz, porque `get_queryset` filtra por titular e um id fora
    // dele simplesmente nao existe. Quem traduz 404 em "sumiu, entao deu
    // certo" e o ViewModel, nao este repositorio.
    if (!conhecida || _apagadas.contains(id)) {
      throw const ApiException(
        ApiFailure.unknown,
        statusCode: 404,
        details: 'Fixture: medição inexistente para este titular.',
      );
    }

    _apagadas.add(id);
    _sent.removeWhere((m) => _idDoEnviado[m.clientCaptureId] == id);
  }

  @override
  Future<Recommendation?> getRecommendation(String clientCaptureId) async {
    await Future.delayed(const Duration(milliseconds: 250));

    // Imita o 500 que o backend dá hoje para medição sem recomendação. Lança
    // ApiException de servidor, e não um erro genérico, porque é isso que o
    // `ApiClient` produziria: o ViewModel tem de degradar em silêncio.
    if (clientCaptureId == _kUuidQueFalha) {
      throw const ApiException(
        ApiFailure.server,
        statusCode: 500,
        details: 'Fixture: imita o 500 de medição sem recomendação.',
      );
    }

    final json = _kRecomendacoesFixture[clientCaptureId];
    // Capturas enviadas nesta execução não têm recomendação: o recomendador
    // não roda no mock. É o caminho "não existe recomendação" de D-75.
    if (json == null) return null;

    return Recommendation.fromJson(json);
  }

  @override
  Future<void> createMeasurement(CapturePayload payload) async {
    await Future.delayed(const Duration(milliseconds: 600));

    // Idempotência imitada: reenviar o mesmo `client_capture_id` não
    // duplica, igual ao `get_or_create` do backend.
    final alreadySent =
        _sent.any((m) => m.clientCaptureId == payload.clientCaptureId);
    if (alreadySent) return;

    // Sem `faceShape`/`topFrameFormat`: o recomendador não roda no mock, então
    // a captura recém-enviada aparece no histórico com o placeholder, que é o
    // que o backend real também devolveria antes de a recomendação existir.
    _idDoEnviado[payload.clientCaptureId] = _proximoId++;
    _sent.add(
      MeasurementSummary(
        clientCaptureId: payload.clientCaptureId,
        userName: 'Usuário Demo',
        capturedAt: payload.capturedAt,
      ),
    );
  }
}
