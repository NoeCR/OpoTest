import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../state/app_state.dart';
import '../../../utils/user_facing_error.dart';
import '../application/failed_questions_export_service.dart';

/// Pide confirmación y deja la lista de fallos y el repaso espaciado a cero.
Future<bool> clearFailedQuestions(BuildContext context) async {
  final user = context.read<AppState>().activeUser;
  if (user == null) return false;

  final accepted = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Limpiar fallos'),
      content: const Text(
        'La lista de preguntas falladas y el repaso espaciado vuelven a cero. '
        'Se conservan el historial, las notas y las marcas. '
        'Si vuelves a fallar una pregunta, entrará otra vez en la lista.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: const Text('Cancelar'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, true),
          child: const Text('Empezar de cero'),
        ),
      ],
    ),
  );
  if (accepted != true || !context.mounted) return false;

  try {
    await context.read<FailedQuestionsExportService>().clearCurrentFails(userId: user.id);
    if (!context.mounted) return false;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Fallos a cero. El historial se mantiene.')),
    );
    return true;
  } catch (e) {
    if (!context.mounted) return false;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(UserFacingError.message(e, context: UserErrorContext.backup))),
    );
    return false;
  }
}
