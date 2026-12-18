import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../database/app_database.dart';
import '../../../state/app_state.dart';
import '../../../theme/app_theme.dart';
import '../domain/temario_node_ref.dart';
import '../domain/temario_node_resolver.dart';

enum _TemarioAction { favorite, details, edit, hide }

Future<void> showTemarioActionsSheet(
  BuildContext context, {
  required TemarioNodeRef node,
}) async {
  final db = context.read<AppDatabase>();
  final appState = context.read<AppState>();
  final userId = appState.activeUser?.id;
  if (userId == null) return;

  final resolver = TemarioNodeResolver(db);
  final summary = await resolver.summary(node);
  final isFavorite = (await db.favoriteTemarioNodeKeys(userId)).contains(node.storageKey);
  if (!context.mounted) return;

  final action = await showModalBottomSheet<_TemarioAction>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (ctx) => SafeArea(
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
                    summary.label,
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${summary.testCount} tests',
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
              onTap: () => Navigator.pop(ctx, _TemarioAction.favorite),
            ),
            ListTile(
              leading: const Icon(Icons.info_outline_rounded),
              title: const Text('Ver detalles'),
              onTap: () => Navigator.pop(ctx, _TemarioAction.details),
            ),
            ListTile(
              leading: const Icon(Icons.edit_outlined),
              title: const Text('Editar'),
              subtitle: const Text('Nombre y código de la sección'),
              onTap: () => Navigator.pop(ctx, _TemarioAction.edit),
            ),
            ListTile(
              leading: Icon(Icons.visibility_off_outlined, color: Colors.red.shade400),
              title: Text('Eliminar', style: TextStyle(color: Colors.red.shade700)),
              subtitle: const Text('Oculta la sección y sus tests'),
              onTap: () => Navigator.pop(ctx, _TemarioAction.hide),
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
    case _TemarioAction.favorite:
      await db.setFavoriteTemarioNode(
        userId: userId,
        nodeKey: node.storageKey,
        favorite: !isFavorite,
      );
      appState.notifyProgressChanged();
      messenger.showSnackBar(
        SnackBar(content: Text(isFavorite ? 'Quitado de favoritos' : 'Añadido a favoritos')),
      );
    case _TemarioAction.details:
      await _showDetailsDialog(context, summary: summary, isFavorite: isFavorite);
    case _TemarioAction.edit:
      final saved = await _showEditDialog(context, node: node, summary: summary);
      if (saved == true) {
        appState.notifyProgressChanged();
        messenger.showSnackBar(const SnackBar(content: Text('Sección actualizada')));
      }
    case _TemarioAction.hide:
      final confirmed = await _confirmHideSection(context, summary.label);
      if (!confirmed) return;
      final ids = await resolver.testIds(node);
      await db.hideTests(ids);
      await db.setFavoriteTemarioNode(userId: userId, nodeKey: node.storageKey, favorite: false);
      appState.notifyProgressChanged();
      messenger.showSnackBar(
        SnackBar(
          content: Text('Sección eliminada (${ids.length} tests ocultos)'),
          action: SnackBarAction(
            label: 'Deshacer',
            onPressed: () async {
              for (final id in ids) {
                await db.unhideTest(id);
              }
              appState.notifyProgressChanged();
            },
          ),
        ),
      );
  }
}

Future<bool> _confirmHideSection(BuildContext context, String name) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Eliminar sección'),
      content: Text(
        '«$name» y todos sus tests dejarán de aparecer en listas, aleatorios y buscador. '
        'Puedes restaurar cada test en Configuración › Tests eliminados.',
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
  required TemarioNodeSummary summary,
  required bool isFavorite,
}) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(summary.label),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (summary.place.isNotEmpty) _DetailRow(label: 'Ubicación', value: summary.place),
          _DetailRow(label: 'Tests', value: '${summary.testCount}'),
          _DetailRow(label: 'Favorita', value: isFavorite ? 'Sí' : 'No'),
        ],
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cerrar'))],
    ),
  );
}

Future<bool?> _showEditDialog(
  BuildContext context, {
  required TemarioNodeRef node,
  required TemarioNodeSummary summary,
}) async {
  final codeController = TextEditingController(text: summary.label);
  final nameController = TextEditingController();
  final result = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Editar sección'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: codeController,
            decoration: const InputDecoration(labelText: 'Código o título corto'),
          ),
          TextField(
            controller: nameController,
            decoration: const InputDecoration(labelText: 'Nombre (opcional)'),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
        TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Guardar')),
      ],
    ),
  );
  if (result != true) return false;

  final db = context.read<AppDatabase>();
  final code = codeController.text.trim();
  final name = nameController.text.trim();
  if (code.isEmpty && name.isEmpty) return false;

  if (node.kind == TemarioNodeKind.examFullSet) return false;

  await db.updateTemarioNodeLabels(
    titleId: node.titleId,
    chapterId: node.chapterId,
    sectionId: node.sectionId,
    code: code.isNotEmpty ? code : null,
    nameEs: name.isNotEmpty ? name : (code.isNotEmpty ? code : null),
  );
  return true;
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