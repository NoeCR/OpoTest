import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../database/app_database.dart';
import '../models/hierarchy_folder_sort_mode.dart';
import '../navigation/app_navigation.dart';
import '../state/app_state.dart';
import '../state/progress_reload.dart';
import '../theme/app_theme.dart';
import '../utils/hierarchy_folder_sort.dart';
import '../utils/qmap.dart';
import '../widgets/app_decorations.dart';
import '../features/temario_actions/domain/temario_node_ref.dart';
import '../features/temario_actions/presentation/temario_actions_sheet.dart';
import '../widgets/hierarchy_folder_sort_bar.dart';
import '../widgets/topic_progress_card.dart';
import 'title_tests_screen.dart';

const _subsectionSortModePrefPrefix = 'hierarchy_subsection_sort_mode_';
const _subsectionCustomOrderPrefPrefix = 'hierarchy_subsection_custom_order_';
const _subsectionCustomOrderLockedPrefPrefix = 'hierarchy_subsection_custom_order_locked_';

/// Lista de capítulos, secciones y tests de artículo (p. ej. art. 10 en Título I).
class HierarchyScreen extends StatefulWidget {
  const HierarchyScreen({
    super.key,
    required this.lawId,
    required this.titleId,
    required this.headerTitle,
    this.headerSubtitle,
    required this.payload,
    this.chapterId,
  });

  final String lawId;
  final String titleId;
  final String headerTitle;
  final String? headerSubtitle;
  final Map<String, dynamic> payload;
  final String? chapterId;

  @override
  State<HierarchyScreen> createState() => _HierarchyScreenState();
}

class _HierarchyScreenState extends State<HierarchyScreen> with ProgressReload {
  Set<String> _attempted = {};
  Set<String> _hidden = {};
  HierarchyFolderSortMode _sortMode = HierarchyFolderSortMode.temario;
  List<String> _customOrder = [];
  List<String> _displayedFolderIds = [];
  bool _customOrderLocked = true;
  bool _subsectionPrefsLoaded = false;

  bool get _isChapter => widget.chapterId != null;

  /// Lista de carpetas con orden personalizable (capítulos del título o secciones del capítulo).
  bool _hasFolderOrder(List<Map<String, dynamic>> rawFolders) => rawFolders.isNotEmpty;

  String get _folderOrderScope => hierarchyFolderOrderScopeKey(
        lawId: widget.lawId,
        titleId: widget.titleId,
        chapterId: widget.chapterId,
      );

  List<Map<String, dynamic>> get _rawFolders {
    final raw = _isChapter ? widget.payload['arSections'] : widget.payload['arChapters'];
    return mapsOf(raw).where((folder) => _folderTestIds(folder).isNotEmpty).toList();
  }

  List<Map<String, dynamic>> _sortedFolders(
    List<Map<String, dynamic>> raw, {
    required bool applyCustomOrder,
  }) {
    if (!applyCustomOrder || raw.isEmpty) {
      return sortHierarchyFolders(raw, HierarchyFolderSortMode.temario);
    }
    final currentIds = [for (final folder in raw) hierarchyFolderId(folder)];
    final effectiveCustomOrder = _sortMode == HierarchyFolderSortMode.custom
        ? mergeSubsectionCustomOrder(_customOrder, currentIds)
        : _customOrder;
    return sortHierarchyFolders(
      raw,
      _sortMode,
      customOrder: effectiveCustomOrder,
    );
  }

  @override
  void initState() {
    super.initState();
    _loadProgress();
    _loadSubsectionSortPrefs();
  }

  Future<void> _loadSubsectionSortPrefs() async {
    final scope = _folderOrderScope;
    final prefs = await SharedPreferences.getInstance();
    final mode = hierarchyFolderSortModeFromStorage(
      prefs.getString('$_subsectionSortModePrefPrefix$scope'),
    );
    final locked = prefs.getBool('$_subsectionCustomOrderLockedPrefPrefix$scope') ?? true;
    final order = _decodeCustomOrder(prefs.getString('$_subsectionCustomOrderPrefPrefix$scope'));
    if (!mounted) return;
    setState(() {
      _sortMode = mode;
      _customOrderLocked = locked;
      _customOrder = order;
      _subsectionPrefsLoaded = true;
    });
  }

  List<String> _decodeCustomOrder(String? raw) {
    if (raw == null || raw.isEmpty) return [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return [];
      return decoded.map((e) => e.toString()).where((id) => id.isNotEmpty).toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> _persistSortMode(HierarchyFolderSortMode mode) async {
    final scope = _folderOrderScope;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('$_subsectionSortModePrefPrefix$scope', mode.storageKey);
  }

  Future<void> _persistCustomOrder(List<String> order) async {
    final scope = _folderOrderScope;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('$_subsectionCustomOrderPrefPrefix$scope', jsonEncode(order));
  }

  Future<void> _persistCustomLock(bool locked) async {
    final scope = _folderOrderScope;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('$_subsectionCustomOrderLockedPrefPrefix$scope', locked);
  }

  Future<void> _setSortMode(HierarchyFolderSortMode mode) async {
    var order = _customOrder;
    if (mode == HierarchyFolderSortMode.custom &&
        order.isEmpty &&
        _displayedFolderIds.isNotEmpty) {
      order = List<String>.from(_displayedFolderIds);
    }
    setState(() {
      _sortMode = mode;
      _customOrder = order;
    });
    await _persistSortMode(mode);
    if (mode == HierarchyFolderSortMode.custom && order.isNotEmpty) {
      await _persistCustomOrder(order);
    }
  }

  Future<void> _toggleCustomLock() async {
    final next = !_customOrderLocked;
    setState(() => _customOrderLocked = next);
    await _persistCustomLock(next);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          next
              ? 'Orden bloqueado. Ya puedes hacer scroll sin mover secciones.'
              : 'Arrastra las secciones para cambiar el orden.',
        ),
      ),
    );
  }

  void _onReorderFolders(int oldIndex, int newIndex) {
    if (newIndex > oldIndex) newIndex -= 1;
    final ids = List<String>.from(_displayedFolderIds);
    if (oldIndex < 0 || oldIndex >= ids.length) return;
    final item = ids.removeAt(oldIndex);
    final insertAt = newIndex.clamp(0, ids.length);
    ids.insert(insertAt, item);
    setState(() {
      _customOrder = ids;
      _displayedFolderIds = ids;
    });
    _persistCustomOrder(ids);
  }

  bool _listEquals(List<String> a, List<String> b) {
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  void _syncCustomOrderIfNeeded(List<String> effectiveCustomOrder, {required bool enabled}) {
    if (!enabled ||
        _sortMode != HierarchyFolderSortMode.custom ||
        _listEquals(effectiveCustomOrder, _customOrder)) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(() => _customOrder = effectiveCustomOrder);
      _persistCustomOrder(effectiveCustomOrder);
    });
  }

  @override
  void onProgressChanged() {
    _loadProgress();
  }

  Future<void> _loadProgress() async {
    final userId = context.read<AppState>().activeUser?.id;
    if (userId == null) return;
    final db = context.read<AppDatabase>();
    final attempted = await db.attemptedTestIds(userId);
    final hidden = await db.hiddenTestIds();
    if (!mounted) return;
    setState(() {
      _attempted = attempted;
      _hidden = hidden;
    });
  }

  List<String> _visible(List<String> ids) => [
        for (final id in ids)
          if (!_hidden.contains(id)) id,
      ];

  String _folderLabel(Map<String, dynamic> folder) {
    final code = cleanText(folder['code']);
    final name = cleanText(folder['name_es']);
    if (code.isNotEmpty) return code;
    return name;
  }

  String? _folderSubtitle(Map<String, dynamic> folder) {
    final name = cleanText(folder['name_es']);
    final code = cleanText(folder['code']);
    if (name.isNotEmpty && name != code) return name;
    return null;
  }

  Future<void> _openChapter(Map<String, dynamic> chapter) async {
    final db = context.read<AppDatabase>();
    final id = chapter['id']?.toString() ?? '';
    final chapterPayload = await db.getChapterPayload(widget.lawId, widget.titleId, id) ??
        {
          'qByChapter': widget.payload['qByChapter'],
          'arArticles': const [],
          'arSections': const [],
        };
    if (!mounted) return;

    final headerTitle = _folderLabel(chapter);
    final headerSubtitle = _folderSubtitle(chapter);
    final chapterTests = allTestIdsFromQMap(chapterPayload['qByChapter'], id);

    if (chapterUsesHierarchy(chapterPayload, id)) {
      await context.pushPage(
        HierarchyScreen(
          lawId: widget.lawId,
          titleId: widget.titleId,
          headerTitle: headerTitle,
          headerSubtitle: headerSubtitle,
          payload: chapterPayload,
          chapterId: id,
        ),
      );
    } else if (chapterTests.isNotEmpty) {
      await context.pushPage(
        TitleTestsScreen(
          lawId: widget.lawId,
          titleId: widget.titleId,
          headerTitle: headerTitle,
          headerSubtitle: headerSubtitle,
          testIds: chapterTests,
        ),
      );
    }
    if (mounted) await _loadProgress();
  }

  Future<void> _openSection(Map<String, dynamic> section) async {
    final id = section['id']?.toString() ?? '';
    final ids = allTestIdsFromQMap(widget.payload['qBySection'], id);
    if (ids.isEmpty) return;
    await context.pushPage(
      TitleTestsScreen(
        lawId: widget.lawId,
        titleId: widget.titleId,
        headerTitle: _folderLabel(section),
        headerSubtitle: _folderSubtitle(section),
        chapterId: widget.chapterId,
        testIds: ids,
      ),
    );
    if (mounted) await _loadProgress();
  }

  Future<void> _openArticle(ArticleTestGroup article) async {
    await context.pushPage(
      TitleTestsScreen(
        lawId: widget.lawId,
        titleId: widget.titleId,
        headerTitle: article.code,
        chapterId: widget.chapterId,
        testIds: article.testIds,
      ),
    );
    if (mounted) await _loadProgress();
  }

  List<String> _folderTestIds(Map<String, dynamic> folder) {
    final id = folder['id']?.toString() ?? '';
    if (_isChapter) {
      return _visible(allTestIdsFromQMap(widget.payload['qBySection'], id));
    }
    return _visible(allTestIdsFromQMap(widget.payload['qByChapter'], id));
  }

  List<String> get _looseTitleTests {
    if (_isChapter) return const [];
    final inChapters = <String>{};
    for (final folder in mapsOf(widget.payload['arChapters'])) {
      inChapters.addAll(_folderTestIds(folder));
    }
    return [
      for (final id in titleLevelTestIds(widget.payload, widget.titleId))
        if (!inChapters.contains(id) && !_hidden.contains(id)) id,
    ];
  }

  void _showFolderActions(Map<String, dynamic> folder) {
    final id = folder['id']?.toString() ?? '';
    if (id.isEmpty) return;
    final node = _isChapter
        ? TemarioNodeRef.section(
            lawId: widget.lawId,
            titleId: widget.titleId,
            chapterId: widget.chapterId ?? '',
            sectionId: id,
          )
        : TemarioNodeRef.chapter(
            lawId: widget.lawId,
            titleId: widget.titleId,
            chapterId: id,
          );
    showTemarioActionsSheet(context, node: node);
  }

  Future<void> _openLooseTests() async {
    final ids = _looseTitleTests;
    if (ids.isEmpty) return;
    await context.pushPage(
      TitleTestsScreen(
        lawId: widget.lawId,
        titleId: widget.titleId,
        headerTitle: 'Otros',
        headerSubtitle: 'Tests aún no clasificados por tema',
        testIds: ids,
      ),
    );
    if (mounted) await _loadProgress();
  }

  String _folderFooter(Map<String, dynamic> folder) {
    final subtitle = _folderSubtitle(folder);
    if (subtitle != null && subtitle.isNotEmpty) return subtitle;
    final text = cleanText(folder['text_es']);
    if (text.isNotEmpty) return text;
    return '';
  }

  Widget _buildFolderCard(Map<String, dynamic> folder, {Widget? trailing}) {
    return TopicProgressCard(
      title: _folderLabel(folder),
      footerLabel: _folderFooter(folder),
      progress: progressCounts(_folderTestIds(folder), _attempted),
      trailing: trailing,
      onTap: () => _isChapter ? _openSection(folder) : _openChapter(folder),
      onLongPress: () => _showFolderActions(folder),
    );
  }

  Widget _buildScrollContent({
    required List<Map<String, dynamic>> folders,
    required List<ArticleTestGroup> articles,
    required List<String> loose,
    required bool reorderEnabled,
  }) {
    if (folders.isEmpty && articles.isEmpty && loose.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text('No hay tests en este bloque', textAlign: TextAlign.center),
        ),
      );
    }

    if (reorderEnabled) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (articles.isNotEmpty)
            ListView(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
              children: [
                for (final article in articles)
                  TopicProgressCard(
                    title: article.code,
                    footerLabel: '',
                    progress: progressCounts(_visible(article.testIds), _attempted),
                    onTap: () => _openArticle(article),
                  ),
              ],
            ),
          Expanded(
            child: ReorderableListView.builder(
              padding: EdgeInsets.fromLTRB(16, articles.isEmpty ? 16 : 8, 16, loose.isEmpty ? 24 : 8),
              itemCount: folders.length,
              buildDefaultDragHandles: false,
              onReorder: _onReorderFolders,
              proxyDecorator: (child, index, animation) {
                return AnimatedBuilder(
                  animation: animation,
                  builder: (context, _) {
                    return Material(
                      elevation: 6,
                      color: Colors.transparent,
                      shadowColor: Colors.black.withValues(alpha: 0.2),
                      child: child,
                    );
                  },
                );
              },
              itemBuilder: (context, i) {
                final folder = folders[i];
                return ReorderableDragStartListener(
                  key: ValueKey(hierarchyFolderId(folder)),
                  index: i,
                  child: _buildFolderCard(
                    folder,
                    trailing: const Icon(
                      Icons.drag_handle_rounded,
                      color: Colors.black38,
                    ),
                  ),
                );
              },
            ),
          ),
          if (loose.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
              child: TopicProgressCard(
                title: 'Otros',
                footerLabel: 'Tests aún no clasificados por tema',
                progress: progressCounts(loose, _attempted),
                onTap: _openLooseTests,
              ),
            ),
        ],
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      children: [
        for (final article in articles)
          TopicProgressCard(
            title: article.code,
            footerLabel: '',
            progress: progressCounts(_visible(article.testIds), _attempted),
            onTap: () => _openArticle(article),
          ),
        for (final folder in folders)
          _buildFolderCard(folder),
        if (loose.isNotEmpty)
          TopicProgressCard(
            title: 'Otros',
            footerLabel: 'Tests aún no clasificados por tema',
            progress: progressCounts(loose, _attempted),
            onTap: _openLooseTests,
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final articles = articleTestGroups(widget.payload)
        .where((article) => _visible(article.testIds).isNotEmpty)
        .toList();
    final rawFolders = _rawFolders;
    final loose = _looseTitleTests;

    final folderOrderEnabled = _hasFolderOrder(rawFolders);
    List<Map<String, dynamic>> folders = rawFolders;
    if (folderOrderEnabled) {
      final currentIds = [for (final folder in rawFolders) hierarchyFolderId(folder)];
      final effectiveCustomOrder = _sortMode == HierarchyFolderSortMode.custom
          ? mergeSubsectionCustomOrder(_customOrder, currentIds)
          : _customOrder;
      folders = sortHierarchyFolders(
        rawFolders,
        _sortMode,
        customOrder: effectiveCustomOrder,
      );
      _displayedFolderIds = [for (final folder in folders) hierarchyFolderId(folder)];
      _syncCustomOrderIfNeeded(effectiveCustomOrder, enabled: folderOrderEnabled);
    } else {
      folders = _sortedFolders(rawFolders, applyCustomOrder: false);
    }

    final showSubsectionSortBar = folderOrderEnabled;
    final reorderEnabled = showSubsectionSortBar &&
        _subsectionPrefsLoaded &&
        _sortMode == HierarchyFolderSortMode.custom &&
        !_customOrderLocked;

    return Scaffold(
      backgroundColor: AppTheme.pageBlue,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          GradientHeader(
            title: widget.headerTitle,
            subtitle: widget.headerSubtitle,
            gradient: AppDecorations.darkHeaderGradient,
          ),
          if (showSubsectionSortBar)
            HierarchyFolderSortBar(
              selected: _sortMode,
              onSelected: _setSortMode,
              customOrderLocked: _customOrderLocked,
              onToggleCustomLock: _toggleCustomLock,
            ),
          Expanded(
            child: _buildScrollContent(
              folders: folders,
              articles: articles,
              loose: loose,
              reorderEnabled: reorderEnabled,
            ),
          ),
        ],
      ),
    );
  }
}
