import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../theme/app_theme.dart';
import '../../../widgets/app_decorations.dart';
import '../application/scheduled_backup_service.dart';
import '../domain/scheduled_backup_config.dart';

class ScheduledBackupSection extends StatelessWidget {
  const ScheduledBackupSection({super.key, required this.onChanged});

  final ValueChanged<String> onChanged;

  Future<void> _pickDirectory(ScheduledBackupService service) async {
    String? path;
    try {
      path = await FilePicker.platform.getDirectoryPath(dialogTitle: 'Carpeta para las copias automáticas');
    } on PlatformException catch (e) {
      onChanged('No se pudo abrir esa carpeta (${e.message ?? e.code}). Elige una dentro de Documentos o Descargas.');
      return;
    }
    if (path == null) return;
    try {
      await service.setDirectory(path);
      onChanged('Las copias automáticas se guardarán en:\n$path');
    } on ScheduledBackupException catch (e) {
      onChanged(e.message);
    }
  }

  Future<void> _runNow(ScheduledBackupService service, BackupKind kind) async {
    final result = await service.runNow(kind);
    onChanged(
      result.ok
          ? 'Copia de ${kind.label.toLowerCase()} guardada:\n${result.filePath}'
          : 'La copia de ${kind.label.toLowerCase()} falló: ${result.error}',
    );
  }

  @override
  Widget build(BuildContext context) {
    final service = context.watch<ScheduledBackupService>();
    final dir = service.directory;
    return SectionCard(
      label: 'Copias automáticas',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Al abrir la app se hace una copia de cada tipo cuando ha pasado su periodo. '
            'Se guardan en la carpeta que elijas y se borran las más antiguas. '
            'Para restaurar, usa Importar en Copias de seguridad y elige el archivo.',
            style: TextStyle(color: Colors.black.withValues(alpha: 0.55), height: 1.35),
          ),
          if (service.running) ...[
            const SizedBox(height: 12),
            const LinearProgressIndicator(color: AppTheme.primary),
          ],
          const SizedBox(height: 12),
          Text('Carpeta', style: AppDecorations.sectionLabel(context)),
          const SizedBox(height: 4),
          Text(
            dir ?? 'Sin elegir: no se hacen copias automáticas.',
            style: TextStyle(
              fontSize: 13,
              color: dir == null ? Colors.black54 : Colors.black87,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: service.running ? null : () => _pickDirectory(service),
                  icon: const Icon(Icons.folder_open_outlined),
                  label: Text(dir == null ? 'Elegir carpeta' : 'Cambiar'),
                ),
              ),
              if (dir != null) ...[
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: service.running
                        ? null
                        : () async {
                            await service.clearDirectory();
                            onChanged('Copias automáticas desactivadas.');
                          },
                    icon: const Icon(Icons.block_outlined),
                    label: const Text('Desactivar'),
                  ),
                ),
              ],
            ],
          ),
          for (final kind in BackupKind.values) ...[
            const SizedBox(height: 16),
            _KindRow(
              kind: kind,
              service: service,
              onRunNow: dir == null || service.running ? null : () => _runNow(service, kind),
            ),
          ],
        ],
      ),
    );
  }
}

class _KindRow extends StatelessWidget {
  const _KindRow({required this.kind, required this.service, required this.onRunNow});

  final BackupKind kind;
  final ScheduledBackupService service;
  final VoidCallback? onRunNow;

  @override
  Widget build(BuildContext context) {
    final config = service.configs[kind]!;
    final status = service.statuses[kind]!;
    final hasError = status.lastError != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          kind == BackupKind.progress ? 'Progreso (todos los perfiles)' : 'Temario (leyes y tests)',
          style: AppDecorations.sectionLabel(context),
        ),
        const SizedBox(height: 4),
        Row(
          children: [
            Expanded(
              child: DropdownButtonFormField<BackupPeriod>(
                value: config.period,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Frecuencia', isDense: true),
                items: [
                  for (final period in BackupPeriod.values)
                    DropdownMenuItem(value: period, child: Text(period.label)),
                ],
                onChanged: (period) {
                  if (period != null) service.setConfig(kind, config.copyWith(period: period));
                },
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: DropdownButtonFormField<int>(
                value: config.keep,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Guardar', isDense: true),
                items: [
                  for (final keep in {...backupKeepOptions, config.keep}.toList()..sort())
                    DropdownMenuItem(value: keep, child: Text('Últimas $keep')),
                ],
                onChanged: (keep) {
                  if (keep != null) service.setConfig(kind, config.copyWith(keep: keep));
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          status.lastRunAt == null ? 'Última copia: nunca' : 'Última copia: ${_formatDate(status.lastRunAt!)}',
          style: const TextStyle(fontSize: 12, color: Colors.black54),
        ),
        if (hasError)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
              'Falló el ${_formatDate(status.lastErrorAt ?? DateTime.now())}: ${status.lastError}',
              style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.error),
            ),
          ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: onRunNow,
            icon: const Icon(Icons.save_alt_outlined, size: 18),
            label: const Text('Copiar ahora'),
          ),
        ),
      ],
    );
  }
}

String _formatDate(DateTime at) {
  final local = at.toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(local.day)}/${two(local.month)}/${local.year} ${two(local.hour)}:${two(local.minute)}';
}
