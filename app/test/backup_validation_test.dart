import 'package:flutter_test/flutter_test.dart';
import 'package:opotest/app_constants.dart';
import 'package:opotest/features/backup/domain/backup_validation.dart';

void main() {
  group('validateContentBackup', () {
    Map<String, dynamic> valid({String app = AppConstants.id}) => {
          'app': app,
          'kind': 'content_backup',
          'version': 1,
          'tests': [],
        };

    test('acepta id opotest', () {
      expect(() => validateContentBackup(valid()), returnsNormally);
    });

    test('acepta un paquete de temario (content_pack)', () {
      expect(
        () => validateContentBackup({
          'app': AppConstants.id,
          'kind': 'content_pack',
          'version': 1,
          'tests': [],
        }),
        returnsNormally,
      );
    });

    test('acepta id de backups antiguos', () {
      expect(
        () => validateContentBackup(valid(app: AppConstants.legacyIds.first)),
        returnsNormally,
      );
    });

    test('rechaza app desconocida', () {
      expect(
        () => validateContentBackup(valid(app: 'otra_app')),
        throwsA(isA<BackupValidationException>()),
      );
    });
  });
}
