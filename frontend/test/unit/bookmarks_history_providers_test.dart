import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nyaya_mitra/core/providers/core_providers.dart';
import 'package:nyaya_mitra/core/storage/local_storage_service.dart';
import 'package:nyaya_mitra/core/storage/storage_keys.dart';
import 'package:nyaya_mitra/features/bookmarks/models/bookmarked_section.dart';
import 'package:nyaya_mitra/features/bookmarks/providers/bookmark_provider.dart';
import 'package:nyaya_mitra/features/bookmarks/screens/saved_screen.dart';
import 'package:nyaya_mitra/features/history/models/history_item.dart';
import 'package:nyaya_mitra/features/history/providers/history_provider.dart';
import 'package:nyaya_mitra/features/history/screens/history_screen.dart';
import 'package:nyaya_mitra/features/home/screens/home_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _ControlledStorage extends LocalStorageService {
  final Map<String, String> data;
  bool failWrite = false;
  int maxConcurrentWrites = 0;
  int _activeWrites = 0;
  Duration writeDelay = Duration.zero;
  int writeCount = 0;

  _ControlledStorage([Map<String, String>? initial])
    : data = Map<String, String>.from(initial ?? const {});

  @override
  Future<String?> getString(String key) async => data[key];

  @override
  Future<bool> setString(String key, String value) async {
    writeCount++;
    _activeWrites++;
    if (_activeWrites > maxConcurrentWrites) {
      maxConcurrentWrites = _activeWrites;
    }
    try {
      if (writeDelay > Duration.zero) {
        await Future<void>.delayed(writeDelay);
      }
      if (failWrite) {
        throw const StorageException('simulated write failure');
      }
      data[key] = value;
      return true;
    } finally {
      _activeWrites--;
    }
  }
}

BookmarkedSection _bm(
  String act,
  dynamic section, {
  String heading = 'Heading',
}) {
  return BookmarkedSection(
    actCode: act,
    sectionNumber: section,
    headingEn: '$heading $section',
    bookmarkedAt: DateTime(2026, 12, 20, 12, 0),
  );
}

HistoryItem _hi(String act, dynamic section, {int minutes = 0}) {
  return HistoryItem(
    actCode: act,
    sectionNumber: section,
    headingEn: 'Heading $section',
    lastViewedAt: DateTime(2026, 12, 20, 12, minutes),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('bookmarkProvider', () {
    test(
      'initializes defensively skipping corrupt individual records',
      () async {
        final storage = _ControlledStorage({
          StorageKeys.bookmarks: jsonEncode([
            _bm('bns', 103).toJson(),
            {'corrupt': true},
            _bm('bns', 103).toJson(), // duplicate
            _bm('bsa', 23).toJson(),
          ]),
        });
        final container = ProviderContainer(
          overrides: [localStorageServiceProvider.overrideWithValue(storage)],
        );
        addTearDown(container.dispose);

        await container.read(bookmarkProvider.notifier).initialize();
        final state = container.read(bookmarkProvider);
        expect(state.isInitialized, isTrue);
        expect(state.bookmarks.length, 2);
        expect(
          container.read(
            isBookmarkedProvider((actCode: 'bns', sectionNumber: '103')),
          ),
          isTrue,
        );
        expect(
          container.read(
            isBookmarkedProvider((actCode: 'bsa', sectionNumber: '23')),
          ),
          isTrue,
        );
      },
    );

    test(
      'adds, deduplicates, groups BNS->BNSS->BSA, toggles, and reloads',
      () async {
        final storage = _ControlledStorage();
        final container = ProviderContainer(
          overrides: [localStorageServiceProvider.overrideWithValue(storage)],
        );
        addTearDown(container.dispose);

        final notifier = container.read(bookmarkProvider.notifier);
        await notifier.addBookmark(_bm('bsa', 10));
        await notifier.addBookmark(_bm('bns', 302));
        await notifier.addBookmark(_bm('bnss', 41));
        await notifier.addBookmark(_bm('bns', 42));
        await notifier.addBookmark(_bm('bns', 42)); // duplicate ignored

        expect(storage.writeCount, 4);
        final grouped = container.read(groupedBookmarksProvider);
        expect(grouped.keys.toList(), ['bns', 'bnss', 'bsa']);
        expect(grouped['bns']!.map((b) => b.sectionNumber).toList(), [42, 302]);

        final nowSaved = await notifier.toggleBookmark(_bm('bns', 42));
        expect(nowSaved, isFalse);
        expect(
          container.read(
            isBookmarkedProvider((actCode: 'bns', sectionNumber: '42')),
          ),
          isFalse,
        );

        // Reload into fresh ProviderContainer
        final reloaded = ProviderContainer(
          overrides: [localStorageServiceProvider.overrideWithValue(storage)],
        );
        addTearDown(reloaded.dispose);
        await reloaded.read(bookmarkProvider.notifier).initialize();
        expect(reloaded.read(bookmarkProvider).bookmarks.length, 3);
      },
    );

    test(
      'optimistically updates and rolls back on persistence failure',
      () async {
        final storage = _ControlledStorage();
        final container = ProviderContainer(
          overrides: [localStorageServiceProvider.overrideWithValue(storage)],
        );
        addTearDown(container.dispose);

        final notifier = container.read(bookmarkProvider.notifier);
        await notifier.initialize();
        storage.failWrite = true;

        final future = notifier.addBookmark(_bm('bns', 77));
        // Optimistically visible immediately
        expect(container.read(bookmarkProvider).isBookmarked(77), isTrue);

        await expectLater(future, throwsA(isA<StorageException>()));
        // Rolled back after failure
        expect(container.read(bookmarkProvider).isBookmarked(77), isFalse);
        expect(
          container.read(bookmarkProvider).errorMessage,
          contains('Failed to save bookmark'),
        );
      },
    );

    test('serializes rapid consecutive writes without overlap', () async {
      final storage = _ControlledStorage()
        ..writeDelay = const Duration(milliseconds: 10);
      final container = ProviderContainer(
        overrides: [localStorageServiceProvider.overrideWithValue(storage)],
      );
      addTearDown(container.dispose);

      final notifier = container.read(bookmarkProvider.notifier);
      await notifier.initialize();

      await Future.wait([
        notifier.addBookmark(_bm('bns', 1)),
        notifier.addBookmark(_bm('bns', 2)),
        notifier.addBookmark(_bm('bns', 3)),
        notifier.addBookmark(_bm('bns', 4)),
        notifier.addBookmark(_bm('bns', 5)),
      ]);

      expect(storage.maxConcurrentWrites, 1);
      expect(container.read(bookmarkProvider).bookmarks.length, 5);

      final persisted =
          jsonDecode(storage.data[StorageKeys.bookmarks]!) as List;
      expect(persisted.length, 5);
    });
  });

  group('historyProvider', () {
    test(
      'deduplicates, reorders, enforces max 20, clears, and reloads',
      () async {
        final storage = _ControlledStorage();
        final container = ProviderContainer(
          overrides: [localStorageServiceProvider.overrideWithValue(storage)],
        );
        addTearDown(container.dispose);

        final notifier = container.read(historyProvider.notifier);
        for (var i = 1; i <= 25; i++) {
          await notifier.recordVisit(_hi('bns', i, minutes: i));
        }

        var state = container.read(historyProvider);
        expect(state.count, HistoryNotifier.maxHistoryItems);
        expect(state.history.first.sectionNumber, 25);
        expect(state.history.last.sectionNumber, 6);

        // Revisiting moves entry to the top
        await notifier.recordVisit(_hi('bns', 10, minutes: 30));
        state = container.read(historyProvider);
        expect(state.count, HistoryNotifier.maxHistoryItems);
        expect(state.history.first.sectionNumber, 10);

        // Reload into fresh container
        final reloaded = ProviderContainer(
          overrides: [localStorageServiceProvider.overrideWithValue(storage)],
        );
        addTearDown(reloaded.dispose);
        await reloaded.read(historyProvider.notifier).initialize();
        expect(reloaded.read(historyProvider).history.first.sectionNumber, 10);

        await notifier.clearHistory();
        expect(container.read(historyProvider).history, isEmpty);
      },
    );

    test(
      'rolls back recordVisit and clearHistory on persistence failure',
      () async {
        final storage = _ControlledStorage();
        final container = ProviderContainer(
          overrides: [localStorageServiceProvider.overrideWithValue(storage)],
        );
        addTearDown(container.dispose);

        final notifier = container.read(historyProvider.notifier);
        await notifier.recordVisit(_hi('bns', 42));

        storage.failWrite = true;
        await expectLater(
          notifier.recordVisit(_hi('bns', 99)),
          throwsA(isA<StorageException>()),
        );
        expect(container.read(historyProvider).count, 1);
        expect(container.read(historyProvider).history.first.sectionNumber, 42);

        await expectLater(
          notifier.clearHistory(),
          throwsA(isA<StorageException>()),
        );
        expect(container.read(historyProvider).count, 1);
      },
    );

    test('serializes rapid consecutive history writes', () async {
      final storage = _ControlledStorage()
        ..writeDelay = const Duration(milliseconds: 10);
      final container = ProviderContainer(
        overrides: [localStorageServiceProvider.overrideWithValue(storage)],
      );
      addTearDown(container.dispose);

      final notifier = container.read(historyProvider.notifier);
      await notifier.initialize();

      await Future.wait([
        for (var i = 1; i <= 5; i++) notifier.recordVisit(_hi('bns', i)),
      ]);

      expect(storage.maxConcurrentWrites, 1);
      expect(container.read(historyProvider).count, 5);
    });
  });

  group('Widget integration with bookmarkProvider & historyProvider', () {
    testWidgets('SavedScreen removes via provider and shows Retry on failure', (
      tester,
    ) async {
      final storage = _ControlledStorage({
        StorageKeys.bookmarks: jsonEncode([_bm('bns', 42).toJson()]),
      });
      final container = ProviderContainer(
        overrides: [localStorageServiceProvider.overrideWithValue(storage)],
      );
      addTearDown(container.dispose);
      await container.read(bookmarkProvider.notifier).initialize();
      storage.failWrite = true;

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: SavedScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('saved_card_bns_42')), findsOneWidget);

      await tester.tap(find.byKey(const Key('remove_bookmark_bns_42')));
      await tester.pumpAndSettle();

      expect(find.textContaining('Failed to remove bookmark'), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);
      expect(find.byKey(const Key('saved_card_bns_42')), findsOneWidget);
      expect(container.read(bookmarkProvider).isBookmarked(42), isTrue);
    });

    testWidgets('HomeScreen and HistoryScreen react to providers', (
      tester,
    ) async {
      final storage = _ControlledStorage();
      final container = ProviderContainer(
        overrides: [localStorageServiceProvider.overrideWithValue(storage)],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: HomeScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('home_empty_history')), findsOneWidget);
      expect(find.byKey(const Key('home_empty_saved')), findsOneWidget);

      await container
          .read(historyProvider.notifier)
          .recordVisit(_hi('bnss', 35));
      await container
          .read(bookmarkProvider.notifier)
          .addBookmark(_bm('bns', 103));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('saved_bns_103')), findsOneWidget);
      expect(find.byKey(const Key('home_empty_history')), findsNothing);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: HistoryScreen()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('BNSS'), findsOneWidget);
      expect(find.text('35'), findsOneWidget);
    });
  });
}
