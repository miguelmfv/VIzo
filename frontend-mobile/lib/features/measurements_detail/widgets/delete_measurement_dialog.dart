// lib/features/measurements_detail/widgets/delete_measurement_dialog.dart

import 'package:flutter/material.dart';

import '../../../shared/themes/app_theme.dart';

/// Confirmação de exclusão de uma medição.
///
/// Devolve `true` SÓ quando o usuário tocou em "Apagar". Fechar o diálogo por
/// fora (toque no barrier, botão voltar do aparelho) faz o `showDialog`
/// devolver `null`, e aqui isso vira `false`: numa ação irreversível, tudo
/// que não é um "sim" explícito é um "não".
///
/// Segue o padrão do diálogo de logout (`_LogoutButton`, em
/// `lib/features/profile/profile_screen.dart`): fundo `AppColors.card`, ação
/// destrutiva em `AppColors.error`, "Cancelar" em `AppColors.textMuted`. O
/// app tem de parecer um só.
///
/// Nenhuma rede acontece aqui — este arquivo só pergunta. Quem chama o
/// ViewModel é a tela.
Future<bool> confirmarExclusaoDeMedicao(BuildContext context) async {
  final confirmado = await showDialog<bool>(
    context: context,
    builder: (dialogContext) {
      final corpo = Theme.of(dialogContext).textTheme.bodyMedium;

      return AlertDialog(
        backgroundColor: AppColors.card,
        title: Text(
          'Apagar esta medição?',
          style: Theme.of(dialogContext).textTheme.titleMedium,
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // As duas consequências que o autor pediu que ficassem explícitas,
            // porque a segunda não é óbvia para quem está olhando a tela: o
            // backend cascateia a exclusão para a Recommendation e para as
            // Frames vinculadas, então não é só "some da lista".
            Text(
              'As métricas extraídas desta captura serão apagadas do '
              'servidor.',
              style: corpo,
            ),
            const SizedBox(height: 8),
            Text(
              'A recomendação de armação vinculada a ela deixa de existir '
              'junto.',
              style: corpo,
            ),
            const SizedBox(height: 12),
            // Em textPrimary com peso, não em vermelho: o vermelho deste
            // diálogo é do botão destrutivo, e dois vermelhos competindo
            // enfraquecem o que de fato é o ponto de não retorno.
            const Text(
              'Não dá para desfazer.',
              style: TextStyle(
                color: AppColors.textPrimary,
                fontFamily: 'DMSans',
                fontSize: 13,
                fontWeight: FontWeight.w600,
                height: 1.5,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text(
              'Cancelar',
              style: TextStyle(color: AppColors.textMuted),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text(
              'Apagar',
              style: TextStyle(color: AppColors.error),
            ),
          ),
        ],
      );
    },
  );

  return confirmado ?? false;
}
