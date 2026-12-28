import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:busymax/l10n/generated/app_localizations.dart';
import 'package:busymax/src/app/app_bootstrap.dart';
import 'package:busymax/src/app/busymax_window_close.dart';
import 'package:busymax/src/dav/ical/dav_native_import.dart';
import 'package:busymax/src/dav/ical/ical_document.dart';
import 'package:busymax/src/dav/ical/ical_recurrence.dart';
import 'package:busymax/src/dav/ical/ical_semantics.dart';
import 'package:busymax/src/journal/presentation/journal_item_details.dart';
import 'package:busymax/src/dav/storage/dav_object_repository.dart';
import 'package:busymax/src/db/app_database.dart';
import 'package:busymax/src/journal/journal_import_review.dart';
import 'package:busymax/src/journal/journal_repository.dart';
import 'package:busymax/src/journal/presentation/journal_pane.dart';
import 'package:busymax/src/journal/presentation/linux_journal_controls.dart';
import 'package:busymax/src/app/busymax_design.dart';
import 'package:busymax/src/journal/presentation/material_journal_controls.dart';
import 'package:busymax/src/ui/common/flutter_material.dart';
import 'package:busymax/src/schedule/schedule_item.dart';
import 'package:busymax/src/providers/busy_provider.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../support/local_journal_fixture.dart';

Finder field(String name) => find.byWidgetPredicate(
  (widget) => widget is TextField && widget.decoration?.labelText == name,
);

void main() {
  testWidgets(
    'journal autosave coalesces rapid edits and flushes the last title before closing',
    (tester) async {
      final db = AppDatabase.memoryForTests();
      addTearDown(db.close);
      await tester.runAsync(() async {
        await seedLocalJournalCollection(db);
        await db.customStatement('CREATE TEMP TABLE writes (id TEXT)');
        await db.customStatement(
          'CREATE TEMP TRIGGER count_writes BEFORE INSERT ON dav_journal_drafts BEGIN INSERT INTO writes VALUES (NEW.id); END',
        );
      });
      final coordinator = BusyMaxWindowCloseCoordinator();
      await tester.binding.setSurfaceSize(const Size(1100, 850));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        ProviderScope(
          overrides: [databaseProvider.overrideWithValue(db)],
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: _JournalEditorFixture(
                controls: const MaterialJournalControls(),
                navigationCoordinator: coordinator,
              ),
            ),
          ),
        ),
      );
      final create = find.text('New journal entry');
      await _wait(tester, create);
      await tester.tap(create);
      await _wait(tester, field('Title'));
      final title = tester.widget<TextField>(field('Title')).controller!;
      for (var i = 1; i <= 50; i++) {
        title.text = 'Edit $i';
      }
      bool? allowed;
      coordinator.requestClose().then((value) => allowed = value);
      for (var i = 0; i < 10 && allowed == null; i++) {
        await _settle(tester);
      }
      expect(allowed, isTrue);
      final result = await tester.runAsync(() async {
        final draft = await db.select(db.davJournalDrafts).getSingle();
        final writes = await db.customSelect('SELECT * FROM writes').get();
        return (jsonDecode(draft.contentJson)['title'], writes.length);
      });
      expect(result?.$1, 'Edit 50');
      expect(result?.$2, inInclusiveRange(1, 2));
      // Let the database drain between edits while advancing the widget clock
      // by less than one autosave interval. Route removal must still flush.
      for (var i = 51; i <= 55; i++) {
        title.text = 'Edit $i';
        await tester.pump(const Duration(milliseconds: 20));
        await tester.runAsync(() => db.customSelect('SELECT 1').get());
      }
      await tester.pumpWidget(const SizedBox());
      await _settle(tester);
      final last = await tester.runAsync(() async {
        final draft = await db.select(db.davJournalDrafts).getSingle();
        final writes = await db.customSelect('SELECT * FROM writes').get();
        return (jsonDecode(draft.contentJson)['title'], writes.length);
      });
      expect(last?.$1, 'Edit 55');
      expect(last?.$2, lessThanOrEqualTo(3));
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'the first description is ready to edit and additional descriptions stay with it',
    (tester) async {
      final db = AppDatabase.memoryForTests();
      addTearDown(db.close);
      await tester.runAsync(() => seedLocalJournalCollection(db));
      await tester.binding.setSurfaceSize(const Size(1100, 1400));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        ProviderScope(
          overrides: [databaseProvider.overrideWithValue(db)],
          child: const MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: _JournalEditorFixture(controls: MaterialJournalControls()),
            ),
          ),
        ),
      );
      final create = find.text('New journal entry');
      await _wait(tester, create);
      await tester.tap(create);
      final descriptions = field('Description');
      await _wait(tester, descriptions);
      final details = find.text('Organization');
      final add = find.text('Add description');
      expect(descriptions, findsOneWidget);
      expect(add, findsOneWidget);
      expect(find.text('Journal details'), findsNothing);
      expect(find.text('Status'), findsNothing);
      await tester.enterText(descriptions, 'Primary notes');
      await tester.tap(details);
      await _settle(tester);
      await tester.tap(add);
      await tester.pump();
      expect(descriptions, findsNWidgets(2));
      await tester.enterText(descriptions.last, 'Further notes');
      await tester.tap(details);
      await _settle(tester);
      expect(descriptions, findsNWidgets(2));
      expect(
        tester.widget<TextField>(descriptions.first).controller!.text,
        'Primary notes',
      );

      expect(find.text('Description settings'), findsNothing);
      expect(find.text('Remove description'), findsNothing);
      final secondOptions = find.byKey(
        const ValueKey('journal-description-options-1'),
      );
      await tester.ensureVisible(secondOptions);
      await tester.tap(secondOptions);
      await _settle(tester);
      expect(find.text('Remove description'), findsOneWidget);
      await tester.tap(find.text('Description settings'));
      await _settle(tester);
      expect(field('Language'), findsOneWidget);
      await tester.ensureVisible(add);
      await tester.tap(add);
      await tester.pump();
      expect(descriptions, findsNWidgets(3));
      final thirdOptions = find.byKey(
        const ValueKey('journal-description-options-2'),
      );
      await tester.ensureVisible(thirdOptions);
      await tester.tap(thirdOptions);
      await _settle(tester);
      await tester.tap(find.text('Remove description'));
      await _settle(tester);
      expect(descriptions, findsNWidgets(2));
      expect(add, findsOneWidget);

      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await _wait(tester, create);
      final repository = JournalRepository(db);
      final raw = await tester.runAsync(() async {
        final entry = (await repository.watchEntries().first).single;
        return (await repository.read(entry)).effectiveRawIcs;
      });
      expect(raw, contains('DESCRIPTION:Primary notes\r\n'));
      expect(raw, contains('DESCRIPTION:Further notes\r\n'));
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'journal people use account identities and structured participants',
    (tester) async {
      final db = AppDatabase.memoryForTests();
      addTearDown(db.close);
      final repository = JournalRepository(db);
      await tester.runAsync(() async {
        await seedLocalJournalCollection(db);
        await db
            .into(db.davAccountServices)
            .insertOnConflictUpdate(
              DavAccountServicesCompanion.insert(
                accountId: 'qa',
                canonicalServiceUri: 'https://example.invalid/dav/',
                canonicalOrigin: 'https://example.invalid',
                calendarUserAddressesJson: const Value(
                  '["mailto:owner@example.invalid"]',
                ),
                discoveredAtUtc: 'now',
              ),
            );
      });
      await tester.binding.setSurfaceSize(const Size(1100, 1400));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        ProviderScope(
          overrides: [databaseProvider.overrideWithValue(db)],
          child: const MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: _JournalEditorFixture(controls: LinuxJournalControls()),
            ),
          ),
        ),
      );
      Future<void> tapRow(String label) async {
        final row = find.widgetWithText(BusyMaxActionRow, label);
        await _wait(tester, row);
        await tester.ensureVisible(row.last);
        await tester.tap(row.last);
        await _settle(tester);
      }

      final create = find.text('New journal entry');
      await _wait(tester, create);
      await tester.tap(create);
      final title = field('Title');
      await _wait(tester, title);
      await tester.enterText(title, 'Journal participant');
      await tapRow('Organizer');
      expect(field('Name or email'), findsNothing);
      await tapRow('owner@example.invalid');
      await tapRow('Add participant');
      final name = field('Participant name');
      final address = field('Calendar address');
      await _wait(tester, name);
      await tester.enterText(name, 'Event speaker');
      await tester.ensureVisible(find.text('Active').last);
      await tester.tap(find.text('Active').last);
      await _settle(tester);
      await tester.tap(find.text('Speaker').last);
      await _settle(tester);
      await tester.enterText(
        field('Participant description'),
        'Talk description',
      );
      await tester.enterText(
        field('Participant URL'),
        'https://example.invalid/talk',
      );
      await tapRow('Done');

      for (final title in ['Planner', 'Press contact']) {
        await tapRow('Add participant');
        await _wait(tester, name);
        await tester.enterText(name, title);
        await tester.enterText(address, 'shared@example.invalid');
        await tapRow('Done');
      }
      await tapRow('Event speaker');
      await _wait(tester, name);
      expect(tester.widget<TextField>(name).controller!.text, 'Event speaker');
      expect(tester.widget<TextField>(address).controller!.text, isEmpty);
      await tester.enterText(name, 'Keynote speaker');
      await tapRow('Done');

      await tester.tap(find.text('Save'));
      await _wait(tester, create);
      final component = await tester.runAsync(() async {
        final entry = (await repository.watchEntries().first).single;
        return (await repository.read(entry)).component.component;
      });
      expect(
        component!.firstProperty('ORGANIZER')?.rawValue,
        'mailto:owner@example.invalid',
      );
      expect(component.propertiesNamed('ATTENDEE'), isEmpty);
      final participants = component.componentsNamed('PARTICIPANT').toList();
      expect(participants, hasLength(3));
      expect(
        participants
            .map((person) => person.firstProperty('UID')?.rawValue)
            .toSet(),
        hasLength(3),
      );
      final speaker = participants.first;
      expect(
        speaker.firstProperty('SUMMARY')?.decodedTextValue,
        'Keynote speaker',
      );
      expect(speaker.firstProperty('PARTICIPANT-TYPE')?.rawValue, 'SPEAKER');
      expect(speaker.firstProperty('CALENDAR-ADDRESS'), isNull);
      expect(
        speaker.firstProperty('DESCRIPTION')?.decodedTextValue,
        'Talk description',
      );
      expect(
        speaker.firstProperty('URL')?.rawValue,
        'https://example.invalid/talk',
      );
      expect(
        participants
            .skip(1)
            .map(
              (person) => person.firstProperty('CALENDAR-ADDRESS')?.rawValue,
            ),
        ['mailto:shared@example.invalid', 'mailto:shared@example.invalid'],
      );
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'journal attachment actions run directly from native grouped rows',
    (tester) async {
      final db = AppDatabase.memoryForTests();
      addTearDown(db.close);
      await tester.runAsync(() => seedLocalJournalCollection(db));
      await tester.binding.setSurfaceSize(const Size(1024, 920));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      var picked = 0;
      final saved = <String>[];
      await tester.pumpWidget(
        ProviderScope(
          overrides: [databaseProvider.overrideWithValue(db)],
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: _JournalEditorFixture(
                controls: const LinuxJournalControls(),
                files: JournalFileActions(
                  read: () async => null,
                  export: (_) async {},
                  pickAttachment: () async {
                    picked++;
                    return (name: 'field-note.bin', bytes: [1, 2, 3]);
                  },
                  saveAttachment: (attachment) async {
                    saved.add(attachment.rawValue);
                    return null;
                  },
                ),
              ),
            ),
          ),
        ),
      );
      final launch = find.text('New journal entry');
      await _wait(tester, launch);
      await tester.tap(launch);
      final pick = find.widgetWithText(BusyMaxActionRow, 'Choose file…');
      final web = find.widgetWithText(BusyMaxActionRow, 'Web link');
      await _wait(tester, pick);
      await tester.ensureVisible(pick);
      await tester.tap(pick);
      final binary = find.widgetWithText(BusyMaxActionRow, 'field-note.bin');
      await _wait(tester, binary);
      expect(picked, 1);
      await tester.ensureVisible(binary);
      await tester.tap(binary);
      await _settle(tester);
      expect(saved, ['AQID']);
      await tester.ensureVisible(web);
      await tester.tap(web);
      final url = field('Web link');
      await _wait(tester, url);
      expect(find.byType(BusyMaxPromptDialog), findsNothing);
      final inline = find.ancestor(
        of: url,
        matching: find.byType(BusyMaxGroupedList),
      );
      final confirm = find.descendant(
        of: inline,
        matching: find.byTooltip('OK'),
      );
      await tester.enterText(url, 'javascript:bad');
      await tester.pump();
      await tester.tap(confirm);
      await _settle(tester);
      expect(
        find.text('Enter an absolute URL, including its scheme.'),
        findsOneWidget,
      );
      expect(tester.widget<TextField>(url).controller!.text, 'javascript:bad');
      await tester.tap(
        find.descendant(of: inline, matching: find.byTooltip('Cancel')),
      );
      await _settle(tester);
      expect(url, findsNothing);
      expect(binary, findsOneWidget);
      await tester.tap(web);
      await _wait(tester, url);
      expect(tester.widget<TextField>(url).controller!.text, isEmpty);
      await tester.enterText(url, 'https://example.invalid/field-notes');
      await tester.pump();
      await tester.tap(confirm);
      final link = find.widgetWithText(
        BusyMaxActionRow,
        'https://example.invalid/field-notes',
      );
      await _settle(tester);
      expect(link, findsOneWidget);
      final remove = find.descendant(
        of: binary,
        matching: find.byTooltip('Remove'),
      );
      await tester.tap(remove);
      await _settle(tester);
      expect(binary, findsNothing);
      expect(link, findsOneWidget);
      final edit = find.descendant(
        of: link,
        matching: find.byTooltip('Replace…'),
      );
      await tester.tap(edit);
      await _wait(tester, url);
      expect(
        tester.widget<TextField>(url).controller!.text,
        'https://example.invalid/field-notes',
      );
      await tester.enterText(url, 'https://example.invalid/revised');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await _wait(tester, find.text('https://example.invalid/revised'));
      final associated = field('URL');
      expect(associated, findsOneWidget);
      await tester.ensureVisible(associated);
      await tester.enterText(associated, 'https://example.invalid/project');
      await tester.ensureVisible(web);
      await tester.tap(web);
      await _wait(tester, url);
      await tester.enterText(url, 'https://example.invalid/unfinished');
      expect(
        await tester.runAsync(() => db.select(db.pendingOps).get()),
        isEmpty,
      );
      final commit = find.text('Save').hitTestable();
      await tester.tap(commit);
      await _settle(tester);
      final pending = (await tester.runAsync(
        () => db.select(db.pendingOps).getSingle(),
      ))!;
      expect(
        pending.requestJson,
        contains('URL:https://example.invalid/project'),
      );
      expect(
        pending.requestJson,
        contains('ATTACH:https://example.invalid/revised'),
      );
      expect(
        pending.requestJson,
        contains('ATTACH:https://example.invalid/unfinished'),
      );
      expect(pending.requestJson, isNot(contains('AQID')));
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'ordinary related items edit the active draft and reopen its target',
    (tester) async {
      final database = AppDatabase.memoryForTests();
      addTearDown(database.close);
      final repository = JournalRepository(database);
      await tester.runAsync(() async {
        final collection = await seedLocalJournalCollection(database);
        await repository.create(collection, title: 'Field event witness');
        await repository.create(collection, title: 'Field note follow-up');
      });
      await tester.binding.setSurfaceSize(const Size(1050, 1050));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final opened = <String>[];
      Widget app() => ProviderScope(
        overrides: [databaseProvider.overrideWithValue(database)],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: _JournalEditorFixture(
              controls: const LinuxJournalControls(),
              openLinkedJournal: (_, item) async => opened.add(item.title),
            ),
          ),
        ),
      );
      await tester.pumpWidget(app());

      Future<void> tapRow(String label) async {
        final row = find.widgetWithText(BusyMaxActionRow, label);
        await _wait(tester, row);
        await tester.ensureVisible(row.last);
        await tester.tap(row.last);
        await _settle(tester);
      }

      Future<void> pick(String label) async {
        final input = field('Search');
        await _wait(tester, input);
        await tester.enterText(input, label);
        await tapRow(label);
      }

      final launch = find.text('New journal entry');
      await _wait(tester, launch);
      await tester.tap(launch);
      await _wait(tester, field('Title'));
      await tester.enterText(field('Title'), 'Draft origin');
      await tapRow('Add related item');
      await pick('Field event witness');
      await tapRow('Field event witness');
      expect(opened, ['Field event witness']);

      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(app());
      await _wait(tester, launch);
      await tester.tap(launch);
      await _wait(tester, field('Title'));
      expect(
        tester.widget<TextField>(field('Title')).controller!.text,
        'Draft origin',
      );
      final edit = find.byTooltip('Change related item');
      await _wait(tester, edit);
      await tester.ensureVisible(edit);
      await tester.tap(edit);
      await pick('Field note follow-up');
      await tapRow('Field note follow-up');
      expect(opened, ['Field event witness', 'Field note follow-up']);
      final relation = find.widgetWithText(
        BusyMaxActionRow,
        'Field note follow-up',
      );
      await tester.tap(
        find.descendant(of: relation, matching: find.byTooltip('Remove')),
      );
      await _settle(tester);
      expect(relation, findsNothing);
      expect(find.text('Field event witness'), findsNothing);
      expect(find.text('Add related item'), findsOneWidget);
      await tester.tap(find.text('Save'));
      await _wait(tester, launch);
      final entries = await tester.runAsync(
        () => database.select(database.davJournalEntries).get(),
      );
      expect(
        entries!.map((entry) => entry.title),
        unorderedEquals([
          'Field event witness',
          'Field note follow-up',
          'Draft origin',
        ]),
      );
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'changing the journal and account keeps the active draft and saves in the selected destination',
    (tester) async {
      final db = AppDatabase.memoryForTests();
      addTearDown(db.close);
      final repository = JournalRepository(db);
      await tester.runAsync(() async {
        final source = await seedLocalJournalCollection(db);
        await db
            .into(db.davCollections)
            .insert(
              source
                  .toCompanion(false)
                  .copyWith(
                    id: const Value('another-journal'),
                    hrefKey: const Value('/dav/another-journal/'),
                    requestUri: const Value(
                      'https://example.invalid/dav/another-journal/',
                    ),
                    displayName: const Value('Another journal'),
                  ),
            );
        await seedLocalJournalCollection(
          db,
          accountId: 'other-account',
          collectionId: 'different-account-journal',
          displayName: 'Other account journal',
        );
        await repository.saveDraft(
          id: 'new:another-journal',
          collectionId: 'another-journal',
          baselineDigest: null,
          contentJson: jsonEncode({
            'version': 2,
            'title': 'A separate saved draft',
            'date': '',
            'zone': '',
            'mode': '',
            'status': '',
            'frequency': '',
            'DESCRIPTION': [],
            'ATTACH': [],
          }),
        );
      });
      await tester.binding.setSurfaceSize(const Size(1100, 1200));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      Future<void> startWorkspace() => tester.pumpWidget(
        ProviderScope(
          overrides: [databaseProvider.overrideWithValue(db)],
          child: const MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: _JournalEditorFixture(controls: MaterialJournalControls()),
            ),
          ),
        ),
      );

      await startWorkspace();

      Finder selector(String label, String selected) =>
          find.byKey(ValueKey((label, selected)));
      Future<void> select(String label, String current, String next) async {
        final dropdown = selector(label, current);
        await _wait(tester, dropdown);
        final button = find.descendant(
          of: dropdown,
          matching: find.byType(DropdownButton<String>),
        );
        final choice = tester
            .widget<DropdownButton<String>>(button)
            .items!
            .singleWhere((item) => item.value == next);
        await tester.tap(button);
        await tester.pumpAndSettle();
        await tester.tap(find.text((choice.child as Text).data!).last);
        await _wait(tester, selector(label, next));
      }

      final create = find.text('New journal entry');
      await _wait(tester, create);
      await tester.tap(create);
      final title = field('Title');
      final description = field('Description');
      await _wait(tester, find.text('A separate saved draft'));
      await tester.tap(create);
      await _wait(tester, title);
      final titlePosition = tester.getTopLeft(title);
      final descriptionPosition = tester.getTopLeft(description);
      for (final value in ['Keep', 'Keep this', 'Keep this title']) {
        await tester.enterText(title, value);
        await _settle(tester);
        expect(tester.getTopLeft(title), titlePosition);
        expect(tester.getTopLeft(description), descriptionPosition);
        final editable = find.descendant(
          of: title,
          matching: find.byType(EditableText),
        );
        expect(
          tester.widget<EditableText>(editable).focusNode.hasFocus,
          isTrue,
        );
        expect(find.text('Draft saved on this device'), findsNothing);
      }
      await tester.tap(description);
      await tester.pump();
      await tester.enterText(description, 'Keep these notes');
      await _settle(tester);
      final controller = tester.widget<TextField>(title).controller;
      void expectContent() {
        expect(
          tester.widget<TextField>(title).controller!.text,
          'Keep this title',
        );
        expect(
          tester.widget<TextField>(description).controller!.text,
          'Keep these notes',
        );
      }

      expectContent();
      await select('Journal', 'source', 'another-journal');
      expect(tester.widget<TextField>(title).controller, same(controller));
      expectContent();
      await select('Account', 'qa', 'other-account');
      expect(tester.widget<TextField>(title).controller, same(controller));
      expectContent();
      expect(selector('Journal', 'different-account-journal'), findsOneWidget);

      await _settle(tester);
      final draft = await tester.runAsync(
        () async => (await repository.listNewDrafts()).singleWhere(
          (draft) => draft.id != 'new:another-journal',
        ),
      );
      await tester.pumpWidget(const SizedBox());
      await startWorkspace();
      await _wait(tester, create);
      expect(draft?.collectionId, 'different-account-journal');
      await tester.tap(create);
      await _wait(tester, selector('Journal', 'different-account-journal'));
      expectContent();

      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await _wait(tester, create);
      final entry = await tester.runAsync(() async {
        final row = (await repository.listEntries()).single;
        return repository.read(row);
      });
      expect(entry?.entry.collectionId, 'different-account-journal');
      expect(entry?.entry.accountId, 'other-account');
      expect(entry?.effectiveRawIcs, contains('SUMMARY:Keep this title\r\n'));
      expect(
        entry?.effectiveRawIcs,
        contains('DESCRIPTION:Keep these notes\r\n'),
      );
      final drafts = await tester.runAsync(
        () => db.select(db.davJournalDrafts).get(),
      );
      expect(drafts?.single.id, 'new:another-journal');
      expect(drafts?.single.contentJson, contains('A separate saved draft'));
      await tester.pumpWidget(const SizedBox());
    },
  );

  test(
    'details resolve the selected occurrence from the current journal view',
    () async {
      final db = AppDatabase.memoryForTests();
      addTearDown(db.close);
      final source = await seedLocalJournalCollection(db);
      final store = DavObjectRepository(database: db);
      String resource(String body) => [
        'BEGIN:VCALENDAR',
        'VERSION:2.0',
        'PRODID:-//BusyMax//Details test//EN',
        'BEGIN:VJOURNAL',
        'UID:details@example.invalid',
        'DTSTAMP:20261126T000000Z',
        'DTSTART:20261126T090000Z',
        'RRULE:FREQ=DAILY;COUNT=2',
        'SUMMARY:Series',
        'DESCRIPTION:Master notes',
        'END:VJOURNAL',
        'BEGIN:VJOURNAL',
        'UID:details@example.invalid',
        'DTSTAMP:20261126T000000Z',
        'RECURRENCE-ID:20261127T090000Z',
        'DTSTART:20261127T110000Z',
        'SUMMARY:Moved entry',
        'STATUS:FINAL',
        'DESCRIPTION:$body',
        'DESCRIPTION:Another visible block',
        'END:VJOURNAL',
        'END:VCALENDAR',
        '',
      ].join('\r\n');
      Future<void> write(String body, String tag) =>
          store.commitConfirmedMutation(
            accountId: source.accountId,
            collectionId: source.id,
            provider: BusyProvider.caldav,
            canonicalObject: DavPreparedObject.parse(
              hrefKey: '/source/details.ics',
              requestUri: Uri.parse(
                'https://example.invalid/source/details.ics',
              ),
              etag: tag,
              contentType: 'text/calendar',
              rawIcsBody: resource(body),
            ),
            completedAtUtc: DateTime.utc(2026, 11, 28),
          );

      await write('Obsolete occurrence notes', '"first"');
      final repository = JournalRepository(db);
      final entry = (await repository.listEntries()).singleWhere(
        (row) => row.recurrenceIdKey != null,
      );
      final earlierProjection = IcalRecurrenceExpander()
          .expand(
            IcalSemanticDocument.parse(resource('Obsolete occurrence notes')),
            rangeStartUtc: DateTime.utc(2026, 11, 27),
            rangeEndUtc: DateTime.utc(2026, 11, 28),
          )
          .single;
      await write('Current occurrence notes', '"second"');
      await (db.update(
        db.davCollections,
      )..where((row) => row.id.equals(source.id))).write(
        const DavCollectionsCompanion(
          currentUserPrivilegesJson: Value('["{DAV:}read"]'),
        ),
      );
      final details = await JournalItemDetails.load(
        repository,
        JournalScheduleItem(
          id: entry.componentId,
          accountId: source.accountId,
          sourceId: source.id,
          provider: BusyProvider.caldav,
          title: 'Moved entry',
          start: DateTime.utc(2026, 11, 27, 11),
          allDay: false,
          searchText: '',
          entry: entry,
          occurrence: earlierProjection,
          capabilities: ScheduleItemCapabilities.editable,
        ),
        'Unavailable',
      );
      expect(details.loadError, isNull);
      expect(details.title, 'Moved entry');
      expect(
        details.occurrence!.start.localValue,
        DateTime.utc(2026, 11, 27, 11),
      );
      expect(details.descriptions, [
        'Current occurrence notes',
        'Another visible block',
      ]);
      expect(details.canEdit, isFalse);
      expect(details.canDelete, isFalse);
      expect(details.canExport, isTrue);
    },
  );

  for (final readOnly in [false, true]) {
    testWidgets(
      'technical properties use information rows outside the ordinary editor (${readOnly ? 'read only' : 'editable'})',
      (tester) async {
        final db = AppDatabase.memoryForTests();
        addTearDown(db.close);
        const uid = 'UID:editor-metadata@example.invalid';
        const stamp = 'DTSTAMP:20261128T000000Z';
        const extension = 'X-EDITOR-FIXTURE:retained';
        const nested = 'X-STATUS-FIXTURE:retained';
        const description = 'DESCRIPTION;DERIVED=TRUE:Derived body';
        await tester.runAsync(() async {
          final source = await seedLocalJournalCollection(db);
          await DavObjectRepository(database: db).commitConfirmedMutation(
            accountId: source.accountId,
            collectionId: source.id,
            provider: BusyProvider.caldav,
            canonicalObject: DavPreparedObject.parse(
              hrefKey: '/source/metadata.ics',
              requestUri: Uri.parse(
                'https://example.invalid/source/metadata.ics',
              ),
              etag: '"metadata"',
              contentType: 'text/calendar',
              rawIcsBody: [
                'BEGIN:VCALENDAR',
                'VERSION:2.0',
                'PRODID:-//BusyMax//QA//EN',
                'BEGIN:VJOURNAL',
                uid,
                stamp,
                'SUMMARY:Metadata fixture',
                'STATUS:FINAL',
                description,
                extension,
                'BEGIN:VSTATUS',
                'STATUS:FINAL',
                nested,
                'END:VSTATUS',
                'END:VJOURNAL',
                'END:VCALENDAR',
                '',
              ].join('\r\n'),
            ),
            completedAtUtc: DateTime.utc(2026, 11, 28),
          );
          if (readOnly) {
            await (db.update(
              db.davCollections,
            )..where((row) => row.id.equals(source.id))).write(
              const DavCollectionsCompanion(
                currentUserPrivilegesJson: Value('["{DAV:}read"]'),
              ),
            );
          }
        });
        await tester.binding.setSurfaceSize(const Size(1100, 1400));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await tester.pumpWidget(
          ProviderScope(
            overrides: [databaseProvider.overrideWithValue(db)],
            child: const MaterialApp(
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: Scaffold(
                body: _JournalEditorFixture(controls: LinuxJournalControls()),
              ),
            ),
          ),
        );
        final entry = find.text('Metadata fixture ·');
        await _wait(tester, entry);
        await tester.tap(entry);
        await _settle(tester);

        final technicalLines = [
          uid,
          stamp,
          extension,
          'VSTATUS',
          nested,
          description,
        ];
        expect(field('Title'), readOnly ? findsNothing : findsOneWidget);
        for (final value in technicalLines) {
          expect(find.text(value), findsNothing);
        }
        expect(find.text('Derived body'), findsOneWidget);

        final details = find.text('Organization');
        await tester.ensureVisible(details);
        await tester.tap(details);
        await _settle(tester);
        for (final value in technicalLines) {
          expect(find.text(value), findsNothing);
        }
        expect(find.text('YYYY-MM-DD'), findsNothing);
        expect(find.text('TZID'), findsNothing);
        expect(find.text('FINAL'), findsNothing);
        expect(find.text('Final'), findsWidgets);

        final technical = find.widgetWithText(
          BusyMaxActionRow,
          'Technical details',
        );
        await tester.ensureVisible(technical);
        await tester.tap(technical);
        await _settle(tester);
        final stored = find.widgetWithText(
          BusyMaxActionRow,
          'Stored properties',
        );
        expect(stored, findsOneWidget);
        await tester.ensureVisible(stored);
        await tester.tap(stored);
        await _settle(tester);

        final identity = find.widgetWithText(BusyMaxActionRow, 'UID');
        expect(identity, findsOneWidget);
        expect(
          find.descendant(of: identity, matching: find.byType(SelectableText)),
          findsOneWidget,
        );
        expect(find.text('editor-metadata@example.invalid'), findsOneWidget);
        expect(find.text(uid), findsNothing);
        expect(find.text(stamp), findsNothing);
        expect(find.text(extension), findsNothing);
        expect(find.text(description), findsNothing);
        expect(field('UID'), findsNothing);

        final child = find.widgetWithText(BusyMaxActionRow, 'VSTATUS').last;
        await tester.ensureVisible(child);
        await tester.tap(child);
        await _settle(tester);
        expect(
          find.widgetWithText(BusyMaxActionRow, 'X-STATUS-FIXTURE'),
          findsOneWidget,
        );
        expect(find.text(nested), findsNothing);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }

  for (final state in ['read only', 'missing', 'revoked in the file picker']) {
    testWidgets(
      'import requires a destination when the invoked source is $state',
      (tester) async {
        final db = AppDatabase.memoryForTests();
        addTearDown(db.close);
        final revokedWhilePicking = state == 'revoked in the file picker';
        late DavCollection source;
        Future<void> revoke() async {
          await (db.update(
            db.davCollections,
          )..where((row) => row.id.equals(source.id))).write(
            DavCollectionsCompanion(
              serverMissing: Value(state == 'missing'),
              currentUserPrivilegesJson: const Value('["{DAV:}read"]'),
            ),
          );
        }

        final alternate = (await tester.runAsync(() async {
          source = await seedLocalJournalCollection(db);
          if (!revokedWhilePicking) await revoke();
          return seedLocalJournalCollection(
            db,
            accountId: 'other-account',
            collectionId: 'other-source',
            displayName: 'Alternate journal',
          );
        }))!;
        var reads = 0;
        final file = utf8.encode(
          [
            'BEGIN:VCALENDAR',
            'VERSION:2.0',
            'PRODID:-//BusyMax//QA//EN',
            'BEGIN:VJOURNAL',
            'UID:destination-check@example.invalid',
            'DTSTAMP:20261128T000000Z',
            'SUMMARY:Destination check',
            'END:VJOURNAL',
            'END:VCALENDAR',
            '',
          ].join('\r\n'),
        );
        await tester.pumpWidget(
          ProviderScope(
            overrides: [databaseProvider.overrideWithValue(db)],
            child: MaterialApp(
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: Scaffold(
                body: JournalPane(
                  action: JournalPaneAction.import,
                  accountId: 'qa',
                  sourceId: 'source',
                  onClose: () {},
                  controls: const MaterialJournalControls(),
                  files: JournalFileActions(
                    read: () async {
                      reads++;
                      if (revokedWhilePicking) await revoke();
                      return file;
                    },
                    export: (_) async {},
                    pickAttachment: () async => null,
                    saveAttachment: (_) async => null,
                  ),
                ),
              ),
            ),
          ),
        );
        final destination = find.byType(DropdownButtonFormField<String>);
        await _wait(tester, destination);
        expect(
          tester
              .widget<DropdownButtonFormField<String>>(destination)
              .initialValue,
          '',
        );
        expect(reads, revokedWhilePicking ? 1 : 0);
        expect(
          find.text('Server permissions changed. Pending edits are paused.'),
          findsOneWidget,
        );
        expect(find.text('Save'), findsNothing);
        expect(
          await tester.runAsync(() => db.select(db.pendingOps).get()),
          isEmpty,
        );
        await tester.tap(destination);
        await tester.pumpAndSettle();
        await tester.tap(find.textContaining(alternate.displayName).last);
        await _wait(tester, find.text('Destination check'));
        expect(reads, 1);
        await tester.tap(find.widgetWithText(FilledButton, 'Save'));
        await _wait(tester, find.text('destination-check@example.invalid'));
        final queued = (await tester.runAsync(
          () => db.select(db.pendingOps).getSingle(),
        ))!;
        expect(queued.accountId, alternate.accountId);
        expect(queued.davCollectionId, alternate.id);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }

  testWidgets(
    'historical journal updates offer bundle export and reviewed reapply',
    (tester) async {
      final directory = Directory.systemTemp.createTempSync(
        'journal-workspace-recovery',
      );
      addTearDown(() => directory.delete(recursive: true));
      final file = File('${directory.path}/legacy.db');
      file.writeAsBytesSync(
        gzip.decode(
          File('test/journal/fixtures/legacy-range-v28.sqlite.gz')
              .readAsBytesSync(),
        ),
      );
      // Migrate on the real clock, then close the file before constructing
      // the widget database with synchronous stream shutdown.
      final rows = (await tester.runAsync(() async {
        final fixture = AppDatabase(NativeDatabase(file));
        try {
          return (
            account: await fixture.select(fixture.accounts).getSingle(),
            collection: await fixture
                .select(fixture.davCollections)
                .getSingle(),
            objects: await fixture.select(fixture.davObjects).get(),
            components: await fixture.select(fixture.davObjectComponents).get(),
            entries: await fixture.select(fixture.davJournalEntries).get(),
            operation: await fixture.select(fixture.pendingOps).getSingle(),
          );
        } finally {
          await fixture.close();
        }
      }))!;
      final database = AppDatabase.memoryForTests();
      addTearDown(database.close);
      final baseline = rows.operation;
      await tester.runAsync(
        () => database.batch((batch) {
          batch.insert(database.accounts, rows.account);
          batch.insert(database.davCollections, rows.collection);
          batch.insertAll(database.davObjects, rows.objects);
          batch.insertAll(database.davObjectComponents, rows.components);
          batch.insertAll(database.davJournalEntries, rows.entries);
          batch.insert(database.pendingOps, baseline);
        }),
      );
      String? recoveryFile;
      await tester.binding.setSurfaceSize(const Size(1100, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        ProviderScope(
          overrides: [databaseProvider.overrideWithValue(database)],
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: _JournalEditorFixture(
                controls: const MaterialJournalControls(),
                files: JournalFileActions(
                  read: () async => null,
                  export: (_) async {},
                  pickAttachment: () async => null,
                  saveAttachment: (_) async => null,
                  exportDraft: (raw) async => recoveryFile = raw,
                ),
              ),
            ),
          ),
        ),
      );
      final note = find.textContaining(RegExp(r'^Series ·'));
      await _wait(tester, note);
      await tester.tap(note);
      final recovery = find.text('Export recovery bundle (JSON)');
      await _wait(tester, recovery);
      await tester.ensureVisible(recovery);
      await tester.tap(recovery);
      await _settle(tester);
      final exported = jsonDecode(recoveryFile!) as Map;
      expect(exported['mutationPatchJson'], baseline.mutationPatchJson);
      expect(exported['baselineIcs'], baseline.baselineRawIcs);
      expect(
        exported['invalidCandidateIcs'],
        contains('SUMMARY:Offline future edit'),
      );
      expect(
        exported['invalidCandidateIcs'],
        contains('SUMMARY:Original detached entry'),
      );
      final apply = find.widgetWithText(
        OutlinedButton,
        'Queue reviewed journal',
      );
      expect(tester.widget<OutlinedButton>(apply).onPressed, isNull);
      final choice = find.text('Offline future edit');
      await tester.ensureVisible(choice);
      await tester.tap(choice);
      await tester.pump();
      expect(tester.widget<OutlinedButton>(apply).onPressed, isNotNull);
      await tester.ensureVisible(apply);
      await tester.tap(apply);
      await _wait(tester, note);
      final repaired = await tester.runAsync(
        () => database.select(database.pendingOps).getSingle(),
      );
      expect(repaired!.id, baseline.id);
      expect(repaired.mutationPatchJson, contains('Offline future edit'));
      expect(
        repaired.mutationPatchJson,
        isNot(contains('Original detached entry')),
      );
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'journal collection controls remain reachable with a narrow keyboard viewport',
    (tester) async {
      final db = AppDatabase.memoryForTests();
      addTearDown(db.close);
      await tester.runAsync(() => seedLocalJournalCollection(db));
      await tester.binding.setSurfaceSize(const Size(320, 560));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        ProviderScope(
          overrides: [databaseProvider.overrideWithValue(db)],
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                viewInsets: const EdgeInsets.only(bottom: 190),
                textScaler: const TextScaler.linear(1.5),
              ),
              child: child!,
            ),
            home: const Scaffold(
              body: _JournalEditorFixture(controls: MaterialJournalControls()),
            ),
          ),
        ),
      );
      final create = find
          .byWidgetPredicate(
            (widget) =>
                widget is OutlinedButton &&
                widget.onPressed != null &&
                widget.child is Text &&
                (widget.child as Text).data == 'New journal',
          )
          .hitTestable();
      await _wait(tester, create);
      await tester.tap(create);
      await tester.pump();
      final title = field('Title');
      await _wait(tester, title);
      await tester.ensureVisible(title);
      await tester.showKeyboard(title);
      await tester.enterText(title, 'Narrow collection');
      await tester.pump();
      final save = find.widgetWithText(FilledButton, 'Create');
      await tester.ensureVisible(save);
      await tester.pump();
      expect(save.hitTestable(), findsOneWidget);
      expect(
        tester.widget<TextField>(title).controller?.text,
        'Narrow collection',
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'journal import reviews partial outcomes and retries only failures',
    (tester) async {
      final db = AppDatabase.memoryForTests();
      addTearDown(db.close);
      await tester.runAsync(() async {
        await seedLocalJournalCollection(db);
        await DavNativeImportService(db).import(
          accountId: 'qa',
          collectionId: 'source',
          preview: NextcloudNativeImportPreview.parse(
            IcalDocument.parse(
              [
                'BEGIN:VCALENDAR',
                'VERSION:2.0',
                'PRODID:-//BusyMax//Import review test//EN',
                'BEGIN:VJOURNAL',
                'UID:known-journal@example.invalid',
                'DTSTAMP:20261125T120000Z',
                'ORGANIZER:mailto:owner@example.invalid',
                'SUMMARY:Original journal',
                'END:VJOURNAL',
                'END:VCALENDAR',
                '',
              ].join('\r\n'),
            ),
          ),
        );
      });
      final message = [
        'BEGIN:VCALENDAR',
        'VERSION:2.0',
        'PRODID:-//BusyMax//Import review test//EN',
        'METHOD:PUBLISH',
        for (final (uid, summary) in [
          ('known-journal@example.invalid', 'Mismatched organizer'),
          ('new-journal@example.invalid', 'Successful sibling'),
        ]) ...[
          'BEGIN:VJOURNAL',
          'UID:$uid',
          'DTSTAMP:20261126T120000Z',
          'ORGANIZER:mailto:other@example.invalid',
          'DTSTART:20261126T090000Z',
          'DESCRIPTION:Reviewed body',
          'SUMMARY:$summary',
          'END:VJOURNAL',
        ],
        'END:VCALENDAR',
        '',
      ].join('\r\n');
      var reads = 0;
      String? recoveryExport;
      await tester.binding.setSurfaceSize(const Size(1100, 850));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      Widget app() => ProviderScope(
        overrides: [databaseProvider.overrideWithValue(db)],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: _JournalEditorFixture(
              controls: const LinuxJournalControls(),
              files: JournalFileActions(
                read: () async {
                  reads++;
                  return Uint8List.fromList(utf8.encode(message));
                },
                export: (_) async {},
                exportDraft: (value) async {
                  recoveryExport = value;
                },
                pickAttachment: () async => null,
                saveAttachment: (_) async => null,
              ),
            ),
          ),
        ),
      );
      await tester.pumpWidget(app());
      await _wait(tester, find.textContaining('Original journal'));
      final import = find.byWidgetPredicate(
        (widget) =>
            widget is OutlinedButton &&
            widget.onPressed != null &&
            widget.child is Text &&
            (widget.child as Text).data == 'Import .ics file',
      );
      await _wait(tester, import);
      await tester.tap(import.first);
      await _wait(tester, find.text('Successful sibling'));
      final save = find.widgetWithText(BusyMaxActionRow, 'Save');
      final export = find.widgetWithText(
        BusyMaxActionRow,
        'Export recovery bundle (JSON)',
      );
      expect(
        find.ancestor(of: save, matching: find.byType(BusyMaxGroupedList)),
        findsOneWidget,
      );
      expect(
        find.ancestor(of: export, matching: find.byType(BusyMaxGroupedList)),
        findsOneWidget,
      );
      await tester.tap(save);
      final organizerError = find.textContaining('organizer differs');
      await _wait(tester, organizerError);
      expect(find.text('new-journal@example.invalid'), findsOneWidget);
      expect(find.text('Successful sibling'), findsNothing);
      await tester.tap(find.text('Close'));
      await _wait(tester, import);
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
      await tester.pumpWidget(app());
      await _wait(tester, import);
      await tester.tap(import.first);
      await _wait(tester, organizerError);
      expect(reads, 1);
      await tester.tap(export);
      await _settle(tester);
      expect(
        JournalImportReview.decode(recoveryExport!).sourceBytes,
        utf8.encode(message),
      );
      await tester.tap(save);
      await _settle(tester);
      expect(organizerError, findsOneWidget);
      final entries = await tester.runAsync(
        () => JournalRepository(db).watchEntries().first,
      );
      expect(
        entries!.map((entry) => entry.title),
        unorderedEquals(['Original journal', 'Successful sibling']),
      );
      await tester.pumpWidget(const SizedBox());
    },
  );

  test(
    'journal import review reopens with queued IDs and exact unsent input',
    () async {
      final directory = await Directory.systemTemp.createTemp('journal-review');
      addTearDown(() => directory.delete(recursive: true));
      final file = File('${directory.path}/review.sqlite');
      var database = AppDatabase(NativeDatabase(file));
      addTearDown(() => database.close());
      await seedLocalJournalCollection(database);
      var reviews = JournalImportReviewRepository(JournalRepository(database));
      const raw =
          'BEGIN:VCALENDAR\r\nVERSION:2.0\r\nPRODID:-//BusyMax//QA//EN\r\n'
          'BEGIN:VJOURNAL\r\nUID:valid\r\nDTSTAMP:20261126T090000Z\r\n'
          'SUMMARY:Retained input\r\nEND:VJOURNAL\r\nEND:VCALENDAR\r\n';
      final source = await database.select(database.davCollections).getSingle();
      await reviews.begin(
        source,
        JournalImportReview(
          NextcloudNativeImportPreview.parse(IcalDocument.parse(raw)),
          utf8.encode(raw),
        ),
      );
      final open = (await reviews.watch().first)!;
      final expectedBody = open.preview.resources.single.rawIcs;
      expect(open.destinationId, source.id);
      await database.customStatement('''
        CREATE TRIGGER fail_review_update BEFORE UPDATE ON dav_journal_drafts
        BEGIN SELECT RAISE(ABORT, 'fixture write failure'); END
      ''');
      await expectLater(reviews.queue(open, source), throwsException);
      expect(await database.select(database.pendingOps).get(), isEmpty);
      expect((await reviews.watch().first)!.encode(), open.encode());
      await database.customStatement('DROP TRIGGER fail_review_update');
      await reviews.queue(open, source);
      await expectLater(reviews.queue(open, source), throwsException);
      final queued = (await database.select(database.pendingOps).get()).single;
      await database.close();
      database = AppDatabase(NativeDatabase(file));
      reviews = JournalImportReviewRepository(JournalRepository(database));
      final resumed = (await reviews.watch().first)!;
      expect(resumed.sourceBytes, utf8.encode(raw));
      expect(resumed.preview.resources.single.rawIcs, expectedBody);
      expect(resumed.destinationId, source.id);
      expect(resumed.results.single.status, NativeImportItemStatus.queued);
      expect(resumed.results.single.operationId, queued.id);
      expect(resumed.remaining(source.id).resources, isEmpty);
      await reviews.discard(resumed);
      expect(await reviews.watch().first, isNull);
      expect(
        (await database.select(database.pendingOps).get()).single.id,
        queued.id,
      );
    },
  );

  testWidgets(
    'a stale journal exposes the complete draft and current version in JSON',
    (tester) async {
      final database = AppDatabase.memoryForTests();
      addTearDown(database.close);
      final repository = JournalRepository(database);
      await tester.runAsync(() async {
        await seedLocalJournalCollection(database);
        await repository.create(
          (await repository.watchSources().first).single,
          title: 'Saved journal',
        );
        final row = (await repository.watchEntries().first).single;
        await repository.saveDraft(
          id: 'entry:${row.componentId}',
          collectionId: 'source',
          baselineDigest: 'prior-digest',
          contentJson: jsonEncode({
            'title': 'Retained title',
            'date': '20261126',
            'mode': 'date',
            'status': 'FINAL',
            'zone': '',
            'frequency': '',
            'DESCRIPTION': [
              {'value': 'Retained body', 'parameters': []},
            ],
            'ATTACH': [
              {
                'value': 'https://example.invalid/draft-attachment',
                'parameters': [],
              },
            ],
            'details': [
              {
                'name': 'LINK',
                'value': 'https://example.invalid/edited',
                'parameters': [
                  {
                    'name': 'VALUE',
                    'values': ['URI'],
                    'wasQuoted': false,
                  },
                ],
              },
              {
                'name': 'RRULE',
                'value': 'FREQ=DAILY;COUNT=3',
                'parameters': [],
              },
            ],
            'children': [
              {
                'name': 'VSTATUS',
                'children': [
                  {'property': 'STATUS', 'value': 'FINAL', 'parameters': []},
                  {
                    'property': 'COMMENT',
                    'value': 'Retained status comment',
                    'parameters': [],
                  },
                ],
              },
            ],
          }),
        );
      });
      String? exported;
      await tester.binding.setSurfaceSize(const Size(1100, 950));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        ProviderScope(
          overrides: [databaseProvider.overrideWithValue(database)],
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: _JournalEditorFixture(
                controls: const LinuxJournalControls(),
                files: JournalFileActions(
                  read: () async => null,
                  export: (_) async {},
                  exportDraft: (value) async {
                    exported = value;
                  },
                  pickAttachment: () async => null,
                  saveAttachment: (_) async => null,
                ),
              ),
            ),
          ),
        ),
      );
      final saved = find.text('Saved journal ·');
      await _wait(tester, saved);
      await tester.tap(saved);
      await _wait(tester, find.text('Retained title'));
      expect(field('Title'), findsNothing);
      const rule = 'FREQ=DAILY;COUNT=3';
      final details = find.widgetWithText(
        BusyMaxActionRow,
        'Technical details',
      );
      expect(find.text(rule), findsNothing);
      expect(find.text('VSTATUS'), findsNothing);
      await tester.ensureVisible(details);
      await tester.tap(details);
      await _settle(tester);
      expect(find.text(rule), findsOneWidget);
      expect(find.widgetWithText(BusyMaxActionRow, 'VSTATUS'), findsOneWidget);
      await tester.tap(find.text('Close').last);
      await _settle(tester);
      final export = find.text('Export recovery bundle (JSON)');
      await tester.scrollUntilVisible(
        export,
        250,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.tap(export);
      await _settle(tester);
      final recovery = (jsonDecode(exported!) as Map).cast<String, Object?>();
      expect(recovery['format'], 'busymax-journal-draft');
      expect(recovery['savedIcalendar'], contains('SUMMARY:Saved journal'));
      final editor = (jsonDecode(recovery['editorStateJson'] as String) as Map)
          .cast<String, Object?>();
      expect(
        jsonEncode(editor['details']),
        contains('https://example.invalid/edited'),
      );
      expect(jsonEncode(editor['details']), contains('FREQ=DAILY;COUNT=3'));
      expect(
        jsonEncode(editor['children']),
        contains('Retained status comment'),
      );
      expect(jsonEncode(editor['DESCRIPTION']), contains('Retained body'));
      expect(jsonEncode(editor['ATTACH']), contains('draft-attachment'));
      final cancel = find.text('Close');
      await tester.ensureVisible(cancel);
      await tester.tap(cancel);
      await _wait(tester, find.text('Discard changes?'));
      await tester.tap(find.text('Discard').last);
      await _wait(tester, saved);
      const unknownDraft =
          '{"version":9000,"unrecognized":{"early":"keep",'
          '"later":["keep", "\\n"]}}';
      final id = await tester.runAsync(() async {
        final row = (await repository.watchEntries().first).single;
        final id = 'entry:${row.componentId}';
        await repository.saveDraft(
          id: id,
          collectionId: 'source',
          baselineDigest: 'prior-digest',
          contentJson: unknownDraft,
        );
        return id;
      });
      await tester.tap(saved);
      await _wait(
        tester,
        find.text('The journal draft could not be saved on this device.'),
      );
      expect(field('Title'), findsNothing);
      await tester.ensureVisible(export);
      await tester.tap(export);
      await _settle(tester);
      expect((jsonDecode(exported!) as Map)['editorStateJson'], unknownDraft);
      final untouched = await tester.runAsync(() => repository.readDraft(id!));
      expect(untouched!.contentJson, unknownDraft);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'failed journal draft saves block close, system back and route exit',
    (tester) async {
      final db = AppDatabase.memoryForTests();
      addTearDown(db.close);
      await tester.runAsync(() async {
        await seedLocalJournalCollection(db);
        await db.customStatement(
          'CREATE TEMP TRIGGER journal_draft_fail BEFORE INSERT ON dav_journal_drafts '
          "BEGIN SELECT RAISE(ABORT, 'fixture draft write failure'); END",
        );
      });
      final coordinator = BusyMaxWindowCloseCoordinator();
      final router = GoRouter(
        initialLocation: '/journals',
        routes: [
          GoRoute(
            path: '/journals',
            onExit: (_, _) => coordinator.requestClose(),
            builder: (_, _) => Scaffold(
              body: _JournalEditorFixture(
                controls: const MaterialJournalControls(),
                navigationCoordinator: coordinator,
              ),
            ),
          ),
          GoRoute(path: '/away', builder: (_, _) => const Text('Away')),
        ],
      );
      addTearDown(router.dispose);
      await tester.binding.setSurfaceSize(const Size(1100, 850));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        ProviderScope(
          overrides: [databaseProvider.overrideWithValue(db)],
          child: MaterialApp.router(
            routerConfig: router,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
          ),
        ),
      );
      final newEntry = find.byWidgetPredicate(
        (widget) =>
            widget is FilledButton &&
            widget.onPressed != null &&
            widget.child is Text &&
            (widget.child as Text).data == 'New journal entry',
      );
      await _wait(tester, newEntry);
      await tester.tap(newEntry);
      await _wait(tester, field('Title'));
      await tester.enterText(field('Title'), 'Unsaved exact text');
      final writeFailed = find.text(
        'The journal draft could not be saved on this device.',
      );
      await _wait(tester, writeFailed);
      await tester.ensureVisible(find.text('Cancel'));
      await tester.tap(find.text('Cancel'));
      await _wait(tester, find.text('Discard changes?'));
      await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
      await _settle(tester);
      expect(field('Title'), findsOneWidget);
      router.go('/away');
      await _settle(tester);
      expect(find.text('Away'), findsNothing);
      expect(
        tester.widget<TextField>(field('Title')).controller!.text,
        'Unsaved exact text',
      );
      await tester.runAsync(
        () => db.customStatement('DROP TRIGGER journal_draft_fail'),
      );
      await tester.ensureVisible(find.text('Retry'));
      await tester.tap(find.text('Retry'));
      await _settle(tester);
      expect(writeFailed, findsNothing);
      router.go('/away');
      await _wait(tester, find.text('Away'));
      router.go('/journals');
      await _wait(tester, newEntry);
      await tester.tap(newEntry);
      await _wait(tester, field('Title'));
      expect(
        tester.widget<TextField>(field('Title')).controller!.text,
        'Unsaved exact text',
      );
      await tester.pumpWidget(const SizedBox());
    },
  );
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _wait(WidgetTester tester, Finder finder) async {
  for (var i = 0; i < 20; i++) {
    if (finder.evaluate().isNotEmpty) return;
    await _settle(tester);
  }
  expect(finder, findsWidgets);
}

class _JournalEditorFixture extends ConsumerStatefulWidget {
  const _JournalEditorFixture({
    required this.controls,
    this.files,
    this.navigationCoordinator,
    this.openLinkedJournal,
  });

  final JournalControls controls;
  final JournalFileActions? files;
  final BusyMaxWindowCloseCoordinator? navigationCoordinator;
  final Future<void> Function(BuildContext, JournalScheduleItem)?
  openLinkedJournal;

  @override
  ConsumerState<_JournalEditorFixture> createState() =>
      _JournalEditorFixtureState();
}

class _JournalEditorFixtureState extends ConsumerState<_JournalEditorFixture> {
  JournalPaneAction? _action;
  JournalScheduleItem? _item;
  late final _entries = JournalRepository(ref.read(databaseProvider))
      .watchEntries();

  @override
  Widget build(BuildContext context) {
    final action = _action;
    if (action != null) {
      return JournalPane(
        action: action,
        item: _item,
        accountId: 'qa',
        sourceId: 'source',
        files: widget.files,
        controls: widget.controls,
        navigationCoordinator: widget.navigationCoordinator,
        openLinkedJournal: widget.openLinkedJournal,
        onClose: () => setState(() => _action = null),
      );
    }
    return StreamBuilder(
      stream: _entries,
      builder: (context, snapshot) => ListView(
        children: [
          FilledButton(
            onPressed: () => setState(() => _action = JournalPaneAction.create),
            child: const Text('New journal entry'),
          ),
          OutlinedButton(
            onPressed: () =>
                setState(() => _action = JournalPaneAction.createCollection),
            child: const Text('New journal'),
          ),
          if (widget.files != null)
            OutlinedButton(
              onPressed: () =>
                  setState(() => _action = JournalPaneAction.import),
              child: const Text('Import .ics file'),
            ),
          for (final entry in snapshot.data ?? const <DavJournalEntry>[])
            ListTile(
              title: Text('${entry.title} ·'),
              onTap: () => setState(() {
                _item = JournalScheduleItem(
                  id: entry.componentId,
                  accountId: entry.accountId,
                  provider: BusyProvider.caldav,
                  sourceId: entry.collectionId,
                  title: entry.title ?? '',
                  start: null,
                  allDay: false,
                  searchText: entry.searchText,
                  entry: entry,
                );
                _action = JournalPaneAction.open;
              }),
            ),
        ],
      ),
    );
  }
}
