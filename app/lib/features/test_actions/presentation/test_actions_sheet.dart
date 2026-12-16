import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../database/app_database.dart';
import '../../../models/question.dart';
import '../../../models/test_stats.dart';
import '../../../navigation/app_navigation.dart';
import '../../../state/app_state.dart';
import '../../../theme/app_theme.dart';
import 'test_content_editor_screen.dart';

enum _TestAction { favorite, details, edit, hide }

class _TestSummary {
  const _TestSummary({
    required this.name,
    required this.place,
    required this.questionCount,
    required this.isCustom,
    required this.isEdited,
  });

  final String name;
  final String place;
  final int questionCount;
  final bool isCustom;
  final bool isEdited;

  static _TestSummary? fromRow(Map<String, dynamic>? row) {
    if (row == null) return null;
    var questionCount = 0;
    try {
      final payload = jsonDecode(row['payload'] as String) as Map<String, dynamic>;
      questionCount = TestDefinition.fromApiJson(payload).questions.length;
    } catch (_) {}
    final place = [
      row['law_code']?.toString() ?? '',
      row['title_name']?.toString() ?? '',
    ].where((s) => s.trim().isNotEmpty).join(' · ');
    return _TestSummary(
      name: row['name']?.toString() ?? 'Test',
      place: place,
      questionCount: questionCount,
      isCustom: row['source'] == AppDatabase.testSourceCustom,
      isEdited: (row['edited'] as num?) == 1,
    );
  }
}

/// Menú de acciones de una tarjeta de test (pulsación larga o clic derecho).
Future<void> showTestActionsSheet(BuildContext context, {required String testId, required int displayIndex}) async {
  final db = context.read<AppDatabase>();
  final appState = context.read<AppState>();
  final userId = appState.activeUser?.id;
  if (userId == null) return;

  final summary = _TestSummary.fromRow(await db.testDetailsRow(testId));
  final isFavorite = (await db.favoriteTestIds(userId)).contains(testId);
  if (!context.mounted) return;

  final label = 'Test ${displayIndex.toString().padLeft(2, '0')}';
  final action = await showModalBottomSheet<_TestAction>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder:
        (ctx) => SafeArea(
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        summary?.name ?? label,
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        summary == null ? label : '$label · ${summary.questionCount} preguntas',
                        style: TextStyle(fontSize: 12, color: Colors.black.withValues(alpha: 0.55)),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: Icon(
                    isFavorite ? Icons.star_rounded : Icons.star_outline_rounded,
                    color: Colors.amber.shade700,
                  ),
                  title: Text(isFavorite ? 'Quitar de favoritos' : 'Añadir a favoritos'),
                  onTap: () => Navigator.pop(ctx, _TestAction.favorite),
                ),
                ListTile(
                  leading: const Icon(Icons.info_outline_rounded),
                  title: const Text('Ver detalles'),
                  enabled: summary != null,
                  onTap: () => Navigator.pop(ctx, _TestAction.details),
                ),
                ListTile(
                  leading: const Icon(Icons.edit_outlined),
                  title: const Text('Editar'),
                  subtitle: const Text('Nombre, preguntas, respuestas y aclaraciones'),
                  enabled: summary != null,
                  onTap: () => Navigator.pop(ctx, _TestAction.edit),
                ),
                ListTile(
                  leading: Icon(Icons.visibility_off_outlined, color: Colors.red.shade400),
                  title: Text('Eliminar', style: TextStyle(color: Colors.red.shade700)),
                  subtitle: const Text('Se oculta; puedes restaurarlo en Configuración'),
                  onTap: () => Navigator.pop(ctx, _TestAction.hide),
                ),
                const SizedBox(height: 8),
              ],
            ),
          ),
        ),
  );
  if (action == null || !context.mounted) return;

  final messenger = ScaffoldMessenger.of(context);
  switch (action) {
    case _TestAction.favorite:
      await db.setFavoriteTest(userId: userId, testId: testId, favorite: !isFavorite);
      appState.notifyProgressChanged();
      messenger.showSnackBar(SnackBar(content: Text(isFavorite ? 'Quitado de favoritos' : 'Añadido a favoritos')));
    case _TestAction.details:
      final stats = await db.statsForTest(userId, testId);
      if (!context.mounted || summary == null) return;
      await _showDetailsDialog(context, summary: summary, stats: stats, isFavorite: isFavorite);
    case _TestAction.edit:
      final saved = await context.pushPage<bool>(TestContentEditorScreen(testId: testId));
      if (saved != true) return;
      appState.notifyProgressChanged();
      messenger.showSnackBar(const SnackBar(content: Text('Test guardado')));
    case _TestAction.hide:
      final confirmed = await _confirmHide(context, summary?.name ?? label);
      if (!confirmed) return;
      await db.hideTest(testId);
      appState.notifyProgressChanged();
      messenger.showSnackBar(
        SnackBar(
          content: const Text('Test eliminado de la lista'),
          action: SnackBarAction(
            label: 'Deshacer',
            onPressed: () async {
              await db.unhideTest(testId);
              appState.notifyProgressChanged();
            },
          ),
        ),
      );
  }
}

Future<bool> _confirmHide(BuildContext context, String name) async {
  final ok = await showDialog<bool>(
    context: context,
    builder:
        (ctx) => AlertDialog(
          title: const Text('Eliminar test'),
          content: Text(
            '«$name» dejará de aparecer en las listas, los tests aleatorios y el buscador. '
            'Tu historial se conserva y puedes restaurarlo desde Configuración › Tests eliminados.',
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
            TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              style: TextButton.styleFrom(foregroundColor: Colors.red),
              child: const Text('Eliminar'),
            ),
          ],
        ),
  );
  return ok == true;
}

Future<void> _showDetailsDialog(
  BuildContext context, {
  required _TestSummary summary,
  required TestStats stats,
  required bool isFavorite,
}) {
  final origin =
      summary.isCustom
          ? 'Test propio'
          : summary.isEdited
          ? 'Importado (editado por ti)'
          : 'Importado';
  return showDialog<void>(
    context: context,
    builder:
        (ctx) => AlertDialog(
          title: Text(summary.name),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (summary.place.isNotEmpty) _DetailRow(label: 'Ubicación', value: summary.place),
              _DetailRow(label: 'Preguntas', value: '${summary.questionCount}'),
              _DetailRow(label: 'Origen', value: origin),
              _DetailRow(label: 'Favorito', value: isFavorite ? 'Sí' : 'No'),
              const Divider(),
              _DetailRow(label: 'Intentos', value: '${stats.attempts}'),
              if (stats.hasAttempts) ...[
                _DetailRow(label: 'Último', value: stats.lastLabel),
                _DetailRow(label: 'Mejor', value: stats.bestLabel),
                _DetailRow(label: 'Media', value: stats.avgLabel),
              ],
            ],
          ),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cerrar'))],
        ),
  );
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 90,
            child: Text(label, style: TextStyle(fontSize: 13, color: Colors.black.withValues(alpha: 0.55))),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppTheme.cardDark),
            ),
          ),
        ],
      ),
    );
  }
}
