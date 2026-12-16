import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:opotest/database/app_database.dart';
import 'package:opotest/features/backup/data/content_backup_repository_impl.dart';

import 'helpers/database_helper.dart';

const _seedPath =
    '../releases/tablet-backups/2026-12-14-tablet-TB370FU-post-purge-b2-refuerzo-t1-t3/OpoTest-content-tablet-backup.json';
const _packPaths = [
  '../releases/individual/Bloque-2/Tema-1/OpoTest-Bloque2-Tema1-Refuerzo-TAI-completo.json',
  '../releases/individual/Bloque-2/Tema-2/OpoTest-Bloque2-Tema2-Refuerzo-TAI-completo.json',
  '../releases/individual/Bloque-2/Tema-5/OpoTest-Bloque2-Tema5-Refuerzo-TAI-completo.json',
];

/// La semilla y los packs son locales (no están en git): sin ellos se salta el grupo.
final _fixturesMissing =
    [_seedPath, ..._packPaths].any((path) => !File(path).existsSync());

/// Semilla realista: Bloque 2 de la copia tablet 2026-12-14 (solo DAVANTE 9151).
Future<Map<String, dynamic>> _bloque2SeedPack() async {
  final backupFile = File(_seedPath);
  final full = jsonDecode(await backupFile.readAsString()) as Map<String, dynamic>;
  final laws = [
    for (final row in full['laws'] as List? ?? [])
      if ((row as Map)['id']?.toString() == '62') row,
  ];
  final titles = [
    for (final row in full['titles'] as List? ?? [])
      if ((row as Map)['id']?.toString() == '9151') row,
  ];
  final tests = [
    for (final row in full['tests'] as List? ?? [])
      if ((row as Map)['title_id']?.toString() == '9151') row,
  ];
  return {
    'app': 'opotest',
    'kind': 'content_backup',
    'version': 1,
    'merge': true,
    'laws': laws,
    'titles': titles,
    'tests': tests,
  };
}

Future<int> _countChapter(AppDatabase db, String chapterId) async {
  final rows = await AppDatabase.db.query(
    'tests',
    where: 'chapter_id = ?',
    whereArgs: [chapterId],
  );
  return rows.length;
}

Set<String> _chapterMainIds(Map<String, dynamic> titlePayload, String chapterId) {
  final qBy = titlePayload['qByChapter'] as Map?;
  final node = qBy?[chapterId] as Map?;
  final main = (node?['mainLevel'] as List? ?? []).map((e) => e.toString()).toSet();
  return main;
}

void main() {
  group('Bloque 2 refuerzo TAI import', () {
    late AppDatabase db;

    setUp(() async {
      db = await setUpTestDatabase();
    });

    tearDown(() async {
      await tearDownTestDatabase();
    });

    test('Tema 1 y 5 refuerzo no borran academia ni Tema 4 refuerzo', () async {
      final repo = ContentBackupRepositoryImpl(db);
      await repo.importPayload(await _bloque2SeedPack());

      expect(await _countChapter(db, '9281'), 3);
      expect(await _countChapter(db, '9282'), 3);
      expect(await _countChapter(db, '9284'), 3);
      expect(await _countChapter(db, '9294'), 24);
      expect(await _countChapter(db, '9291'), 0);
      expect(await _countChapter(db, '9295'), 0);

      final t1Pack = jsonDecode(
        await File('../releases/individual/Bloque-2/Tema-1/OpoTest-Bloque2-Tema1-Refuerzo-TAI-completo.json')
            .readAsString(),
      ) as Map<String, dynamic>;
      expect(t1Pack['replace_on_import'], isNull);
      expect(t1Pack.containsKey('replace_on_import'), isFalse);
      final t1Title = (t1Pack['titles'] as List).first as Map<String, dynamic>;
      expect((t1Title['payload'] as Map).containsKey('replace_on_import'), isFalse);
      await repo.importPayload(t1Pack);

      expect(await _countChapter(db, '9281'), 3);
      expect(await _countChapter(db, '9282'), 3);
      expect(await _countChapter(db, '9294'), 24);
      expect(await _countChapter(db, '9291'), 9);

      final t5Pack = jsonDecode(
        await File('../releases/individual/Bloque-2/Tema-5/OpoTest-Bloque2-Tema5-Refuerzo-TAI-completo.json')
            .readAsString(),
      ) as Map<String, dynamic>;
      expect(t5Pack.containsKey('replace_on_import'), isFalse);
      await repo.importPayload(t5Pack);

      expect(await _countChapter(db, '9281'), 3);
      expect(await _countChapter(db, '9282'), 3);
      expect(await _countChapter(db, '9284'), 3);
      expect(await _countChapter(db, '9294'), 24);
      expect(await _countChapter(db, '9291'), 9);
      expect(await _countChapter(db, '9295'), 12);

      final titleRow = await AppDatabase.db.query('titles', where: 'id = ?', whereArgs: ['9151']);
      final payload = jsonDecode(titleRow.first['payload'] as String) as Map<String, dynamic>;
      final chapters = (payload['arChapters'] as List).map((e) => (e as Map)['id'].toString()).toSet();
      expect(chapters, containsAll(['9281', '9282', '9283', '9284', '9285', '9291', '9294', '9295']));

      final ids9291 = _chapterMainIds(payload, '9291');
      expect(ids9291.length, 9);
      expect(ids9291, contains('92090'));
      expect(ids9291, contains('92098'));

      final ids9295 = _chapterMainIds(payload, '9295');
      expect(ids9295.length, 12);
      expect(ids9295, contains('92078'));
      expect(ids9295, contains('92089'));
    });

    test('Tema 2 refuerzo TAI no borra academia ni otros refuerzos', () async {
      final repo = ContentBackupRepositoryImpl(db);
      await repo.importPayload(await _bloque2SeedPack());

      expect(await _countChapter(db, '9282'), 3);
      expect(await _countChapter(db, '9291'), 0);

      final t2Pack = jsonDecode(
        await File('../releases/individual/Bloque-2/Tema-2/OpoTest-Bloque2-Tema2-Refuerzo-TAI-completo.json')
            .readAsString(),
      ) as Map<String, dynamic>;
      await repo.importPayload(t2Pack);

      expect(await _countChapter(db, '9282'), 3);
      expect(await _countChapter(db, '9284'), 3);
      expect(await _countChapter(db, '9294'), 24);
      expect(await _countChapter(db, '9292'), 11);

      final titleRow = await AppDatabase.db.query('titles', where: 'id = ?', whereArgs: ['9151']);
      final payload = jsonDecode(titleRow.first['payload'] as String) as Map<String, dynamic>;
      final ids9292 = _chapterMainIds(payload, '9292');
      expect(ids9292.length, 11);
      expect(ids9292, contains('92006'));
      expect(ids9292, contains('92100'));
    });

    test('purge_chapter_ids en el JSON no borra tests existentes', () async {
      final repo = ContentBackupRepositoryImpl(db);
      await repo.importPayload(await _bloque2SeedPack());
      expect(await _countChapter(db, '9294'), 24);

      final pack = await _bloque2SeedPack();
      pack['purge_chapter_ids'] = ['9294', '9281'];
      await repo.importPayload(pack);

      expect(await _countChapter(db, '9294'), 24);
      expect(await _countChapter(db, '9281'), 3);
    });
  }, skip: _fixturesMissing ? 'Faltan JSON locales en releases/' : false);
}