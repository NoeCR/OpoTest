import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../database/app_database.dart';
import '../../../state/app_state.dart';
import '../../../theme/app_theme.dart';
import '../../../widgets/app_decorations.dart';

/// Tests que el usuario ha eliminado (ocultado) desde el menú de la tarjeta.
class HiddenTestsScreen extends StatefulWidget {
  const HiddenTestsScreen({super.key});

  @override
  State<HiddenTestsScreen> createState() => _HiddenTestsScreenState();
}

class _HiddenTestsScreenState extends State<HiddenTestsScreen> {
  List<Map<String, dynamic>> _rows = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final rows = await context.read<AppDatabase>().hiddenTestsWithPlace();
    if (!mounted) return;
    setState(() {
      _rows = rows;
      _loading = false;
    });
  }

  Future<void> _restore(Map<String, dynamic> row) async {
    final appState = context.read<AppState>();
    final messenger = ScaffoldMessenger.of(context);
    await context.read<AppDatabase>().unhideTest(row['id'] as String);
    appState.notifyProgressChanged();
    messenger.showSnackBar(SnackBar(content: Text('«${_name(row)}» restaurado')));
    await _load();
  }

  String _name(Map<String, dynamic> row) => row['name']?.toString() ?? 'Test ${row['id']}';

  String _subtitle(Map<String, dynamic> row) {
    final place = [
      row['law_code']?.toString() ?? '',
      row['title_name']?.toString() ?? '',
    ].where((s) => s.trim().isNotEmpty).join(' · ');
    final at = DateTime.tryParse(row['hidden_at']?.toString() ?? '');
    final date = at == null ? '' : 'Eliminado el ${at.day}/${at.month}/${at.year}';
    return [place, date].where((s) => s.isNotEmpty).join('\n');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.pageBlue,
      appBar: AppBar(
        title: const Text('Tests eliminados'),
        backgroundColor: AppTheme.primary,
        foregroundColor: Colors.white,
      ),
      body:
          _loading
              ? const Center(child: CircularProgressIndicator())
              : _rows.isEmpty
              ? const Center(
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: Text(
                    'No has eliminado ningún test.\nMantén pulsada una tarjeta de test para ver sus opciones.',
                    textAlign: TextAlign.center,
                  ),
                ),
              )
              : ListView.separated(
                padding: const EdgeInsets.all(16),
                itemCount: _rows.length,
                separatorBuilder: (_, __) => const SizedBox(height: 10),
                itemBuilder: (context, i) {
                  final row = _rows[i];
                  return DecoratedBox(
                    decoration: AppDecorations.card(),
                    child: ListTile(
                      title: Text(_name(row), style: const TextStyle(fontWeight: FontWeight.bold)),
                      subtitle: Text(_subtitle(row)),
                      isThreeLine: _subtitle(row).contains('\n'),
                      trailing: TextButton.icon(
                        onPressed: () => _restore(row),
                        icon: const Icon(Icons.restore),
                        label: const Text('Restaurar'),
                      ),
                    ),
                  );
                },
              ),
    );
  }
}
