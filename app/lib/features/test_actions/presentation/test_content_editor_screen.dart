import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../database/app_database.dart';
import '../../../theme/app_theme.dart';
import '../../custom_tests/domain/custom_question_draft.dart';
import '../../custom_tests/presentation/widgets/custom_question_editor_card.dart';
import '../domain/test_edit.dart';

/// Edita nombre y preguntas de cualquier test (importado o propio).
/// Devuelve `true` al guardar.
class TestContentEditorScreen extends StatefulWidget {
  const TestContentEditorScreen({super.key, required this.testId});

  final String testId;

  @override
  State<TestContentEditorScreen> createState() => _TestContentEditorScreenState();
}

class _TestContentEditorScreenState extends State<TestContentEditorScreen> {
  final _nameCtrl = TextEditingController();
  final _scrollController = ScrollController();
  List<CustomQuestionDraft> _questions = [];
  bool _loading = true;
  bool _notFound = false;
  bool _saving = false;
  bool _dirty = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final test = await context.read<AppDatabase>().getTest(widget.testId);
    if (!mounted) return;
    setState(() {
      _loading = false;
      if (test == null) {
        _notFound = true;
        return;
      }
      _nameCtrl.text = test.name;
      _questions = questionDraftsFromTest(test);
    });
  }

  void _updateQuestion(int index, CustomQuestionDraft q) {
    setState(() {
      _questions = List.of(_questions)..[index] = q;
      _dirty = true;
    });
  }

  void _removeQuestion(int index) {
    if (_questions.length <= 1) return;
    setState(() {
      _questions = List.of(_questions)..removeAt(index);
      _dirty = true;
    });
  }

  void _addQuestion() {
    setState(() {
      _questions = [..._questions, CustomQuestionDraft.empty()];
      _dirty = true;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) return;
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
      );
    });
  }

  Future<void> _save() async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      validateEditedTest(_nameCtrl.text, _questions);
    } on TestEditValidationException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
      return;
    }
    setState(() => _saving = true);
    try {
      await context.read<AppDatabase>().saveEditedTest(
        testId: widget.testId,
        name: _nameCtrl.text,
        questions: questionsFromDrafts(_questions),
        originIndices: [for (final q in _questions) q.originIndex],
      );
      if (!mounted) return;
      _dirty = false;
      Navigator.pop(context, true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<bool> _confirmDiscard() async {
    final discard = await showDialog<bool>(
      context: context,
      builder:
          (ctx) => AlertDialog(
            title: const Text('Descartar cambios'),
            content: const Text('Tienes cambios sin guardar. ¿Salir sin guardarlos?'),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Seguir editando')),
              TextButton(
                onPressed: () => Navigator.pop(ctx, true),
                style: TextButton.styleFrom(foregroundColor: Colors.red),
                child: const Text('Descartar'),
              ),
            ],
          ),
    );
    return discard == true;
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final navigator = Navigator.of(context);
        if (await _confirmDiscard() && mounted) {
          _dirty = false;
          navigator.pop(false);
        }
      },
      child: Scaffold(
        backgroundColor: AppTheme.pageBlue,
        appBar: AppBar(
          title: const Text('Editar test'),
          backgroundColor: AppTheme.primary,
          foregroundColor: Colors.white,
          actions: [
            if (!_notFound)
              TextButton(
                onPressed: _saving || _loading ? null : _save,
                child:
                    _saving
                        ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                        : const Text('Guardar', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
              ),
          ],
        ),
        body:
            _loading
                ? const Center(child: CircularProgressIndicator())
                : _notFound
                ? const Center(child: Text('No se encontró el test.'))
                : ListView(
                  controller: _scrollController,
                  padding: const EdgeInsets.all(16),
                  children: [
                    Card(
                      elevation: 0,
                      color: Colors.white,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            TextField(
                              controller: _nameCtrl,
                              decoration: const InputDecoration(
                                labelText: 'Nombre del test',
                                border: OutlineInputBorder(),
                              ),
                              onChanged: (_) => setState(() => _dirty = true),
                            ),
                            const SizedBox(height: 10),
                            Text(
                              'Si borras preguntas, sus marcas y respuestas guardadas se eliminan; '
                              'las del resto se conservan. Si tenías este test a medias, se descartará.',
                              style: TextStyle(fontSize: 12, color: Colors.black.withValues(alpha: 0.55), height: 1.35),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    for (var i = 0; i < _questions.length; i++)
                      CustomQuestionEditorCard(
                        key: ValueKey('edit-q-$i-${widget.testId}'),
                        index: i,
                        question: _questions[i],
                        canRemove: _questions.length > 1,
                        onChanged: (q) => _updateQuestion(i, q),
                        onRemove: () => _removeQuestion(i),
                      ),
                    OutlinedButton.icon(
                      onPressed: _addQuestion,
                      icon: const Icon(Icons.add),
                      label: const Text('Añadir pregunta'),
                    ),
                    const SizedBox(height: 80),
                  ],
                ),
      ),
    );
  }
}
