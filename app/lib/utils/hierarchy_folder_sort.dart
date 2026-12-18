import '../models/hierarchy_folder_sort_mode.dart';
import 'law_sort.dart';
import 'qmap.dart';

int hierarchyFolderTemarioOrder(Map<String, dynamic> folder) =>
    int.tryParse(folder['order']?.toString() ?? '0') ?? 0;

String hierarchyFolderId(Map<String, dynamic> folder) => folder['id']?.toString() ?? '';

int _customOrderRank(Map<String, dynamic> folder, List<String> customOrder) {
  final index = customOrder.indexOf(hierarchyFolderId(folder));
  return index < 0 ? customOrder.length : index;
}

List<Map<String, dynamic>> sortHierarchyFolders(
  List<Map<String, dynamic>> folders,
  HierarchyFolderSortMode mode, {
  List<String> customOrder = const [],
}) {
  final sorted = List<Map<String, dynamic>>.from(folders);
  sorted.sort((a, b) {
    final primary = switch (mode) {
      HierarchyFolderSortMode.temario =>
        hierarchyFolderTemarioOrder(a).compareTo(hierarchyFolderTemarioOrder(b)),
      HierarchyFolderSortMode.custom =>
        _customOrderRank(a, customOrder).compareTo(_customOrderRank(b, customOrder)),
    };
    if (primary != 0) return primary;
    return hierarchyFolderTemarioOrder(a).compareTo(hierarchyFolderTemarioOrder(b));
  });
  return sorted;
}

/// Clave de preferencias para una lista de carpetas del temario bajo un padre.
///
/// - Sin [chapterId]: hijos del título (`arChapters`), p. ej. temas bajo Bloque 2.
/// - Con [chapterId]: subsecciones del capítulo (`arSections`).
String hierarchyFolderOrderScopeKey({
  required String lawId,
  required String titleId,
  String? chapterId,
}) =>
    chapterId == null ? '$lawId|$titleId' : '$lawId|$titleId|$chapterId';

List<String> mergeSubsectionCustomOrder(List<String> savedOrder, Iterable<String> currentIds) =>
    mergeCustomLawOrder(savedOrder, currentIds);