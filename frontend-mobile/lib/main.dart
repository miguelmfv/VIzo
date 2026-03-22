// lib/main.dart

import 'package:face_app/core/navigation/main_scaffold.dart';
import 'package:flutter/material.dart';
import 'shared/themes/app_theme.dart';
import 'features/home/home_screen.dart';

void main() {
  runApp(const MediLogApp());
}

class MediLogApp extends StatelessWidget {
  const MediLogApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'MediLog',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark,
      home: const MainScaffold(),
    );
  }
}
