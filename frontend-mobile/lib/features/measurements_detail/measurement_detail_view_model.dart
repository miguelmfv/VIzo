// lib/features/measurements_detail/measurement_detail_view_model.dart

import 'package:flutter/foundation.dart';

import '../../core/network/api_exception.dart';
import '../../data/models/measurement_detail.dart';
import '../../data/models/recommendation.dart';
import '../../data/repository/measurement_repository.dart';

enum MeasurementDetailStatus { idle, loading, loaded, error }

class MeasurementDetailViewModel extends ChangeNotifier {
  final MeasurementRepository _repository;

  /// `client_capture_id` — o UUID gerado pelo app na captura. É a chave de
  /// busca do backend (`GET /api/v1/measurement/?uuid=...`), não a PK.
  final String clientCaptureId;

  MeasurementDetailViewModel({
    required MeasurementRepository repository,
    required this.clientCaptureId,
  }) : _repository = repository;

  MeasurementDetailStatus status = MeasurementDetailStatus.idle;

  /// A medição achatada, como o `MeasurementSerializer` a devolve.
  ///
  /// Antes era `MeasurementDetail?`, que modela uma RECOMMENDATION e exige
  /// `recommendation_uuid` / `recommended_format` — campos que este endpoint
  /// não devolve. `Measurement` casa campo a campo com a resposta real.
  Measurement? measurement;

  String? errorMessage;

  /// A recomendação da medição, quando existe E tem conteúdo utilizável.
  ///
  /// `null` cobre QUATRO caminhos diferentes, e é de propósito que eles
  /// caiam todos no mesmo lugar (D-75):
  ///
  ///   1. não existe `Recommendation` para esta medição;
  ///   2. a busca FALHOU — e hoje ela falha com **500** justamente no caso
  ///      mais comum, medição sem recomendação (o `get_queryset` do
  ///      `RecommendationMeasurementViewSet` devolve um `Response` do DRF de
  ///      dentro do método, e o `list()` estoura em cima dele);
  ///   3. a `Recommendation` existe mas veio com `face_shape` vazio e/ou
  ///      `frame_ranking` vazio — não é hipótese, há duas linhas assim no
  ///      banco real, criadas por um caminho que não é o recomendador;
  ///   4. a resposta não era parseável.
  ///
  /// Em todos os quatro, a tela mantém o 'ainda não calculado' que já existia
  /// e o botão do popup NÃO APARECE. Nenhum dado falso, nenhum formato de
  /// rosto chutado, nenhum mock disfarçado de dado.
  Recommendation? recommendation;

  /// A medição carregou, mas há recomendação para mostrar?
  bool get temRecomendacao => recommendation != null;

  /// Controla só a exibição da seção "mostrar mais" — não dispara nenhuma
  /// chamada de rede, já que os dados completos vêm junto com a medição.
  bool isExpanded = false;

  Future<void> load() async {
    status = MeasurementDetailStatus.loading;
    errorMessage = null;
    notifyListeners();

    try {
      measurement = await _repository.getMeasurementDetail(clientCaptureId);
      status = MeasurementDetailStatus.loaded;
      // DEPOIS da medição, e em bloco próprio: a recomendação é OPCIONAL e a
      // falha dela não pode derrubar a medição, que é o conteúdo principal
      // da tela. Por isso não está no mesmo `try` acima.
      recommendation = await _carregarRecomendacao();
    } on ApiException catch (e) {
      errorMessage = e.failure.userMessage;
      status = MeasurementDetailStatus.error;
    } catch (_) {
      errorMessage = 'Não foi possível carregar os dados da medição.';
      status = MeasurementDetailStatus.error;
    }

    notifyListeners();
  }

  /// Busca a recomendação e engole QUALQUER falha.
  ///
  /// Engolir erro normalmente é defeito, e aqui é a decisão certa por um
  /// motivo que vale além do bug do 500: a medição é o conteúdo da tela, e a
  /// recomendação é um extra que pode legitimamente não existir. Mostrar erro
  /// vermelho, ou pior, derrubar a tela da medição, porque um extra opcional
  /// faltou seria errado mesmo com o backend perfeito.
  ///
  /// Não notifica nem guarda `errorMessage`: a ausência de recomendação não é
  /// erro do ponto de vista de quem usa o app — é o estado normal de toda
  /// medição feita antes do recomendador existir.
  Future<Recommendation?> _carregarRecomendacao() async {
    try {
      final recomendacao = await _repository.getRecommendation(clientCaptureId);
      // Recommendation que existe e não tem conteúdo utilizável é tratada
      // como ausência: é o caminho 3 de D-75.
      if (recomendacao == null || !recomendacao.temRecomendacaoUtilizavel) {
        return null;
      }
      return recomendacao;
    } catch (_) {
      return null;
    }
  }

  bool _excluindo = false;

  /// `true` enquanto o DELETE esta no ar. A tela desabilita o botao por aqui.
  bool get excluindo => _excluindo;

  String? _erroExclusao;

  /// Mensagem de falha da exclusao, em portugues, ou `null`. Limpa a cada
  /// tentativa nova: sem isso, um erro velho reaparece depois de um segundo
  /// toque que deu certo.
  String? get erroExclusao => _erroExclusao;

  /// Apaga a medicao no servidor. `true` = apagou, `false` = falhou.
  ///
  /// NUNCA relanca: a tela decide o que fazer pelo booleano e por
  /// [erroExclusao].
  ///
  /// 404 CONTA COMO SUCESSO, e e a unica traducao de codigo HTTP que este
  /// metodo faz. O servidor devolve 404 tanto para medicao ja apagada quanto
  /// para id de outro titular (o `get_queryset` filtra por `user`), e nos dois
  /// casos a frase verdadeira para quem usa o app e a mesma: a medicao nao
  /// esta mais la. Mostrar erro mandaria a pessoa tentar de novo para apagar
  /// algo que ja nao existe. A decisao fica AQUI, e nao no repositorio, pelo
  /// mesmo motivo do 500 de `getRecommendation`: o repositorio relata a
  /// verdade do servidor, o ViewModel decide o que ela significa na tela.
  ///
  /// Efeito colateral util: como 404 e sucesso, dois toques no botao nao
  /// produzem erro -- o segundo DELETE acha a medicao ja apagada e volta
  /// `true`. Por isso nao ha trava de reentrancia aqui.
  Future<bool> excluirMedicao() async {
    final medicao = measurement;

    // Sem medicao carregada nao existe PK para enviar: `id` so chega no
    // `MeasurementSerializer`, isto e, depois de `load()` dar certo. A tela
    // ja desabilita a lixeira neste estado; isto aqui e a rede de seguranca.
    // Nao e so evitar o estouro do `!`: o `catch` generico la embaixo ja
    // devolveria `false`, porem com a mensagem errada ("nao foi possivel
    // excluir"), que manda a pessoa tentar de novo sem dizer o motivo.
    if (medicao == null) {
      _erroExclusao = 'A medição ainda não foi carregada. Tente novamente.';
      notifyListeners();
      return false;
    }

    _excluindo = true;
    _erroExclusao = null;
    notifyListeners();

    try {
      await _repository.deleteMeasurement(medicao.id);
      return true;
    } on ApiException catch (e) {
      if (e.statusCode == 404) return true;
      _erroExclusao = e.failure.userMessage;
      return false;
    } catch (_) {
      _erroExclusao = 'Não foi possível excluir a medição.';
      return false;
    } finally {
      _excluindo = false;
      notifyListeners();
    }
  }

  void toggleExpanded() {
    isExpanded = !isExpanded;
    notifyListeners();
  }

  /// Métricas cruas extraídas da própria medição, mostradas quando o
  /// usuário expande "mostrar mais". Mantidas num Map simples pra facilitar
  /// a renderização em lista na tela.
  Map<String, dynamic> get extraMetrics {
    final m = measurement;
    if (m == null) return const {};

    return {
      'Pose (yaw)': m.yaw,
      'Pose (pitch)': m.pitch,
      'Pose (roll)': m.roll,
      'Probabilidade sorrindo': m.smilingProbability,
      'Olho esquerdo aberto': m.leftEyeOpenProbability,
      'Olho direito aberto': m.rightEyeOpenProbability,
      'Altura / largura do rosto': m.heightToWidthRatio,
      'Testa / largura do rosto': m.foreheadToFaceWidthRatio,
      'Maxilar / largura do rosto': m.jawToFaceWidthRatio,
      'Largura do rosto / distância entre olhos': m.faceWidthToEyeDistanceRatio,
    };
  }
}
