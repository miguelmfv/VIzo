// lib/main.dart

import 'package:face_app/core/navigation/main_scaffold.dart';
import 'package:flutter/material.dart';
import 'shared/themes/app_theme.dart';
import 'features/home/home_screen.dart';
import 'camera_test_foda.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const VizoApp());
}


class VizoApp extends StatelessWidget {
  const VizoApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Vizo',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark,
      home: const MainScaffold(),
    );
  }
}
