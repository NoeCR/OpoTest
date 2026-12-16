import 'package:flutter_test/flutter_test.dart';
import 'package:opotest/features/temario_actions/domain/temario_node_ref.dart';

void main() {
  test('storageKey y parseKey son simétricos', () {
    final cases = [
      TemarioNodeRef.title(lawId: '1', titleId: '10'),
      TemarioNodeRef.chapter(lawId: '1', titleId: '10', chapterId: '20'),
      TemarioNodeRef.section(lawId: '1', titleId: '10', chapterId: '20', sectionId: '30'),
      TemarioNodeRef.examFullSet(lawId: '62'),
    ];
    for (final ref in cases) {
      final parsed = TemarioNodeRef.parseKey(ref.storageKey);
      expect(parsed?.kind, ref.kind);
      expect(parsed?.lawId, ref.lawId);
    }
  });
}