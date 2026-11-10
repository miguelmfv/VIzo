// Formatação de datas sem depender do pacote intl.

String _twoDigits(int n) => n.toString().padLeft(2, '0');

/// Formata uma data no padrão usado nos cards do histórico:
/// "hoje · 14:32", "ontem · 09:15" ou "16/02 · 11:00".
String formatRelativeDate(DateTime dateTime) {
  final now = DateTime.now();
  final local = dateTime.toLocal();
  final time = '${_twoDigits(local.hour)}:${_twoDigits(local.minute)}';

  final today = DateTime(now.year, now.month, now.day);
  final date = DateTime(local.year, local.month, local.day);
  final diffDays = today.difference(date).inDays;

  if (diffDays == 0) return 'hoje · $time';
  if (diffDays == 1) return 'ontem · $time';

  return '${_twoDigits(local.day)}/${_twoDigits(local.month)} · $time';
}

/// Formata data e hora por extenso: "09/11/2026 23:47".
///
/// Usada no resumo da tela de Perfil. A tela de detalhe tem hoje uma cópia
/// privada deste mesmo formato (`_formatCapturedAt`); não a unifiquei para
/// não alterar um arquivo fora do escopo desta tarefa — é uma linha de
/// troca quando o autor quiser.
String formatAbsoluteDate(DateTime dateTime) {
  final local = dateTime.toLocal();
  final day = _twoDigits(local.day);
  final month = _twoDigits(local.month);
  final hour = _twoDigits(local.hour);
  final minute = _twoDigits(local.minute);

  return '$day/$month/${local.year} $hour:$minute';
}
