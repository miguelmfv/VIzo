import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

class CameraHeader extends StatelessWidget {

  final VoidCallback onBack;

  const CameraHeader({required this.onBack});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Stack(
        alignment: Alignment.center,
        children: [
          // Logo/nome centralizado
          const Text(
            'FaceID',                   // 🔁 Substituir pelo nome real do app
            style: TextStyle(
              color: Colors.white,
              fontSize: 20,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.2,
            ),
          ),

          // Botão voltar — alinhado à esquerda
          Align(
            alignment: Alignment.centerLeft,
            child: Semantics(
              label: 'Voltar',
              button: true,
              child: GestureDetector(
                onTap: onBack,
                child: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.08),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: Colors.white.withOpacity(0.15),
                    ),
                  ),
                  child: const Icon(
                    Icons.chevron_left_rounded,
                    color: Colors.white,
                    size: 26,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}