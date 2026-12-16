import 'package:citecoach/features/thinkly/spaces.dart';
import 'package:citecoach/core/database/database_provider.dart';
import 'package:citecoach/core/database/migrations.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'dart:io';
import 'package:citecoach/app.dart';
import 'package:citecoach/core/services/storage_service.dart' as storage;
import 'package:citecoach/core/theme/theme_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final errors = <String>[];
  FlutterError.onError = (e) {
    errors.add(e.exceptionAsString());
    print(e.toString());
  };
  SharedPreferences.setMockInitialValues({'thinkly_intro_seen_v1': true});
  final prefs = await SharedPreferences.getInstance();
  sqfliteFfiInit();
  final db =
      await databaseFactoryFfiNoIsolate.openDatabase(inMemoryDatabasePath);
  final batch = db.batch();
  DatabaseMigrations.createDocumentsTable(batch);
  DatabaseMigrations.createDocumentPagesTable(batch);
  await batch.commit();
  runApp(ProviderScope(overrides: [
    databaseProvider.overrideWith((ref) async => db),
    sharedPreferencesProvider.overrideWithValue(prefs),
    storage.storageServiceProvider
        .overrideWithValue(storage.StorageService(prefs))
  ], child: const CiteCoachApp()));
  Future<void> expectText(String word, {bool tap = false}) async {
    await Future<void>.delayed(const Duration(milliseconds: 1100));
    final texts = <String>[];
    Element? found;
    void visit(Element e) {
      final w = e.widget;
      if (w is Text) {
        texts.add(w.data ?? '');
        if (w.data == word) found = e;
      }
      e.visitChildren(visit);
    }

    WidgetsBinding.instance.rootElement!.visitChildren(visit);
    if (found == null) throw StateError('Missing $word in $texts');
    print('PASS $word');
    if (tap) {
      VoidCallback? callback;
      found!.visitAncestorElements((e) {
        final w = e.widget;
        if (w is ButtonStyleButton) callback = w.onPressed;
        if (w is ListTile) callback = w.onTap;
        if (w is InkWell) callback = w.onTap;
        if (w is NavigationBar)
          callback = () => w.onDestinationSelected!(w.destinations.indexWhere(
              (d) => d is NavigationDestination && d.label == word));
        return callback == null;
      });
      if (callback == null) throw StateError('No action: $word');
      callback!();
    }
  }

  try {
    await expectText('Get started', tap: true);
    await expectText('Continue', tap: true);
    await expectText('Download for offline use');
    await expectText('Use scanning and maths without AI', tap: true);
    await expectText('Listen to meeting');
    await expectText('Scan',tap:true);
    await expectText('Open camera');
    await expectText('Chat', tap: true);
    await expectText('Thinkly Spaces', tap: true);
    await expectText('Thinkly Agents');
    await expectText('Thinkly Flows');
    await WidgetsBinding.instance.handlePopRoute();
    await expectText('Learn', tap: true);
    await expectText('Create a maths test', tap: true);
    await expectText('Generate test', tap: true);
    await expectText('Save or share test PDF');
    await expectText('Save or share answer key PDF');
    final store = SpaceStore(db);
    await store.init();
    for (final name in ['Work', 'Education', 'Personal']) {
      final id = await db.insert('documents',
          {'title': name, 'file_path': name, 'imported_at': '2026'});
      await db.insert('document_pages',
          {'document_id': id, 'page_number': 1, 'page_text': 'Review ' + name});
      await store.assign(id, name);
      await store.add(name, 'agent', name, 'Test');
      await store.add(name, 'flow', name, 'Test');
    }
    for (final name in ['Work', 'Education', 'Personal']) {
      if ((await store.excerpts(name, 'review')).single['body'] !=
              'Review ' + name ||
          (await store.tools(name)).length != 2)
        throw StateError('Space mismatch');
    }
    await store.assign(1, 'Personal');
    if ((await store.excerpts('Work', '')).isNotEmpty)
      throw StateError('Move failed');
    print('PASS Space isolation, moves, agents and flows');
    if (errors.isNotEmpty) throw StateError(errors.join('\n'));
    exit(0);
  } catch (e) {
    print(e);
    exit(1);
  }
}
