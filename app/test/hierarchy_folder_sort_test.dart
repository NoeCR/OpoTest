import 'package:flutter_test/flutter_test.dart';
import 'package:opotest/models/hierarchy_folder_sort_mode.dart';
import 'package:opotest/utils/hierarchy_folder_sort.dart';

Map<String, dynamic> _folder(String id, {int order = 0}) => {
      'id': id,
      'order': order,
      'code': id,
    };

void main() {
  group('sortHierarchyFolders', () {
    final folders = [
      _folder('a', order: 1),
      _folder('b', order: 2),
      _folder('c', order: 3),
    ];

    test('temario respeta order del payload', () {
      final sorted = sortHierarchyFolders(folders, HierarchyFolderSortMode.temario);
      expect(sorted.map(hierarchyFolderId).toList(), ['a', 'b', 'c']);
    });

    test('personalizado respeta el orden guardado', () {
      final sorted = sortHierarchyFolders(
        folders,
        HierarchyFolderSortMode.custom,
        customOrder: ['c', 'a', 'b'],
      );
      expect(sorted.map(hierarchyFolderId).toList(), ['c', 'a', 'b']);
    });

    test('personalizado añade ids nuevos al final', () {
      final sorted = sortHierarchyFolders(
        folders,
        HierarchyFolderSortMode.custom,
        customOrder: ['b'],
      );
      expect(sorted.map(hierarchyFolderId).toList(), ['b', 'a', 'c']);
    });
  });

  group('mergeSubsectionCustomOrder', () {
    test('conserva orden, omite desaparecidos y añade nuevos al final', () {
      expect(
        mergeSubsectionCustomOrder(['b', 'gone', 'a', 'b'], ['a', 'c', 'b']),
        ['b', 'a', 'c'],
      );
    });
  });

  test('hierarchyFolderSortModeFromStorage usa temario por defecto', () {
    expect(hierarchyFolderSortModeFromStorage(null), HierarchyFolderSortMode.temario);
    expect(hierarchyFolderSortModeFromStorage('custom'), HierarchyFolderSortMode.custom);
  });

  test('scope key para hijos del título (Bloque 2 → temas)', () {
    expect(
      hierarchyFolderOrderScopeKey(lawId: '62', titleId: '9151'),
      '62|9151',
    );
  });

  test('scope key para subsecciones de un capítulo', () {
    expect(
      hierarchyFolderOrderScopeKey(lawId: '62', titleId: '9151', chapterId: '9281'),
      '62|9151|9281',
    );
  });
}