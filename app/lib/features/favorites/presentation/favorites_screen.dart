import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../database/app_database.dart';
import '../../../features/test_actions/presentation/test_actions_sheet.dart';
import '../../../models/test_stats.dart';
import '../../../navigation/app_navigation.dart';
import '../../../screens/title_tests_screen.dart';
import '../../../services/test_launcher.dart';
import '../../../state/app_state.dart';
import '../../../state/progress_reload.dart';
import '../../../theme/app_theme.dart';
import '../../../utils/qmap.dart';
import '../../../widgets/app_decorations.dart';
import '../../../widgets/test_picker_card.dart';
import '../../../widgets/topic_progress_card.dart';
import '../../temario_actions/domain/temario_node_ref.dart';
import '../../temario_actions/domain/temario_node_resolver.dart';

class FavoritesScreen extends StatefulWidget {
  const FavoritesScreen({super.key});

  @override
  State<FavoritesScreen> createState() => _FavoritesScreenState();
}

class _FavoritesScreenState extends State<FavoritesScreen> with ProgressReload {
  Set<String> _attempted = {};
  Set<String> _favorites = {};
  Set<String> _hidden = {};
  List<_FavoriteSectionEntry> _sections = [];
  List<String> _soloTestIds = [];
  Map<String, TestStats> _stats = {};
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void onProgressChanged() => _load();

  Future<void> _load() async {
    final db = context.read<AppDatabase>();
    final userId = context.read<AppState>().activeUser?.id;
    if (userId == null) return;

    final nodeKeys = await db.favoriteTemarioNodeKeys(userId);
    final favoriteTests = await db.favoriteTestIds(userId);
    final attempted = await db.attemptedTestIds(userId);
    final hidden = await db.hiddenTestIds();
    final resolver = TemarioNodeResolver(db);

    final sections = <_FavoriteSectionEntry>[];
    final testsInSections = <String>{};
    for (final key in nodeKeys) {
      final ref = TemarioNodeRef.parseKey(key);
      if (ref == null) continue;
      final summary = await resolver.summary(ref);
      final testIds = await resolver.testIds(ref);
      final visible = [for (final id in testIds) if (!hidden.contains(id)) id];
      if (visible.isEmpty) continue;
      testsInSections.addAll(visible);
      sections.add(_FavoriteSectionEntry(ref: ref, summary: summary, testIds: visible));
    }

    final solo = [
      for (final id in favoriteTests)
        if (!testsInSections.contains(id) && !hidden.contains(id)) id,
    ];
    final stats = solo.isEmpty ? <String, TestStats>{} : await db.statsForTests(userId, solo);

    if (!mounted) return;
    setState(() {
      _sections = sections;
      _soloTestIds = solo;
      _attempted = attempted;
      _favorites = favoriteTests;
      _hidden = hidden;
      _stats = stats;
      _loading = false;
    });
  }

  Future<void> _openSection(_FavoriteSectionEntry entry) async {
    await context.pushPage(
      TitleTestsScreen(
        lawId: entry.ref.lawId,
        titleId: entry.ref.titleId.isEmpty ? entry.ref.lawId : entry.ref.titleId,
        headerTitle: entry.summary.label,
        headerSubtitle: entry.summary.place,
        chapterId: entry.ref.chapterId,
        testIds: entry.testIds,
      ),
    );
    if (mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.pageBlue,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const GradientHeader(
            title: 'Favoritos',
            subtitle: 'Secciones y tests que marcaste',
            gradient: AppDecorations.darkHeaderGradient,
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _sections.isEmpty && _soloTestIds.isEmpty
                    ? const Center(
                        child: Padding(
                          padding: EdgeInsets.all(24),
                          child: Text(
                            'Mantén pulsada una sección del temario o un test para añadirlo aquí.',
                            textAlign: TextAlign.center,
                          ),
                        ),
                      )
                    : ListView(
                        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                        children: [
                          for (final entry in _sections)
                            TopicProgressCard(
                              title: entry.summary.label,
                              footerLabel: entry.summary.place,
                              progress: progressCounts(entry.testIds, _attempted),
                              trailing: const Icon(Icons.star_rounded, color: Colors.amber, size: 20),
                              onTap: () => _openSection(entry),
                            ),
                          if (_soloTestIds.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            Text(
                              'Tests sueltos',
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                color: Colors.black.withValues(alpha: 0.6),
                              ),
                            ),
                            const SizedBox(height: 8),
                            TestPickerGrid(
                              ids: _soloTestIds,
                              stats: _stats,
                              favorites: _favorites,
                              onOpen: (id) async {
                                await TestLauncher.start(context, testId: id);
                                if (mounted) await _load();
                              },
                              onActions: (id, index) => showTestActionsSheet(
                                context,
                                testId: id,
                                displayIndex: index,
                              ),
                            ),
                          ],
                        ],
                      ),
          ),
        ],
      ),
    );
  }
}

class _FavoriteSectionEntry {
  const _FavoriteSectionEntry({
    required this.ref,
    required this.summary,
    required this.testIds,
  });

  final TemarioNodeRef ref;
  final TemarioNodeSummary summary;
  final List<String> testIds;
}