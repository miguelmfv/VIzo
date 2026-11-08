import 'package:face_app/shared/widgets/app_navigation_bar.dart';
import 'package:flutter/material.dart';

import '../../data/repository/measurement_repository.dart';
import '../../features/home/home_screen.dart';
import '../../shared/themes/app_theme.dart';
import '../network/api_client.dart';


class MainScaffold extends StatefulWidget {
  const MainScaffold({super.key});

  @override
  State<MainScaffold> createState() => _MainScaffoldState();
}

class _MainScaffoldState extends State<MainScaffold> {
  // índice da aba ativa — 0 = home, 1 = perfil
  int _currentIndex = 0;

  // lista de telas — ordem importa, tem que bater com o índice
  static final _screens = [
    HomeScreen(repository: ApiMeasurementRepository(apiClient: ApiClient())),
    const Scaffold(body: Center(child: Text('Em breve'))),
  ];

  void _onTabTapped(int index) {
    setState(() {
      _currentIndex = index;
    });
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
      ),
    );
  }
}