import 'package:face_app/shared/widgets/app_navigation_bar.dart';
import 'package:flutter/material.dart';

import '../../features/camera/camera_page.dart';
import '../../features/home/home_screen.dart';
import '../../features/home/home_view_model.dart';
import '../../features/profile/profile_screen.dart';
import '../../shared/themes/app_theme.dart';
import '../di/app_dependencies.dart';

class MainScaffold extends StatefulWidget {
  const MainScaffold({super.key});

  @override
  State<MainScaffold> createState() => _MainScaffoldState();
}

class _MainScaffoldState extends State<MainScaffold> {
  // índice da aba ativa — 0 = home, 1 = perfil
  int _currentIndex = 0;

  /// O ViewModel da home vive AQUI, não dentro da HomeScreen, porque quem
  /// sabe que uma captura acabou de ser enviada é este scaffold (é ele que
  /// abre a câmera). Com o VM aqui, voltar da câmera recarrega o histórico.
  late final HomeViewModel _homeViewModel;

  /// Antes esta lista era `static final` e instanciava
  /// `ApiMeasurementRepository(apiClient: ApiClient())` à mão, contornando o
  /// `AppDependencies` — que é justamente quem respeita a flag
  /// `USE_FAKE_API`. Resultado: `--dart-define=USE_FAKE_API=true` não tinha
  /// efeito na home.
  ///
  /// Agora é de INSTÂNCIA, e isso importa agora que existe sessão: sendo
  /// `static`, a lista era construída uma vez por processo, então a home
  /// (e o seu ViewModel, com o histórico de quem estava logado antes)
  /// sobrevivia ao logout e reaparecia com dados do usuário anterior.
  late final List<Widget> _screens;

  @override
  void initState() {
    super.initState();

    _homeViewModel = HomeViewModel(
      repository: AppDependencies.instance.measurementsRepository,
    )..load();

    _screens = [
      HomeScreen(viewModel: _homeViewModel),
      // A aba Perfil recebe o MESMO ViewModel da home: o resumo de uso sai
      // das medições já carregadas, sem segunda chamada de rede. Como o
      // IndexedStack mantém as duas telas montadas, o ListenableBuilder de
      // lá acompanha qualquer recarga feita aqui.
      ProfileScreen(homeViewModel: _homeViewModel),
    ];
  }

  @override
  void dispose() {
    _homeViewModel.dispose();
    super.dispose();
  }

  void _onTabTapped(int index) {
    setState(() {
      _currentIndex = index;
    });
  }

  /// Abre a câmera e, na volta, recarrega o histórico se algo foi enviado
  /// (decisão D-2: não navegamos para o detalhe, porque o POST não devolve
  /// recomendação — o histórico é atualizado por recarga da listagem).
  Future<void> _openCamera() async {
    final sent = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => const CameraPage()),
    );

    if (!mounted || sent != true) return;

    setState(() => _currentIndex = 0);
    await _homeViewModel.load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,

      // IndexedStack mantém todas na memória, mostra só a ativa
      body: IndexedStack(
        index: _currentIndex,
        children: _screens,
      ),

      bottomNavigationBar: AppNavigationBar(
        currentIndex: _currentIndex,
        onTap: _onTabTapped, // passa a função para a navbar
        onCapture: _openCamera,
      ),
    );
  }
}
