import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/debug_loading.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/storage/local_storage_service.dart';
import '../../../core/storage/storage_keys.dart';
import '../controllers/bookmark_controller.dart';
import '../models/bookmarked_section.dart';

String _bookmarkKey(String actCode, dynamic sectionNumber) {
  final normalizedAct = actCode.trim().isNotEmpty
      ? actCode.trim().toLowerCase()
      : 'bns';
  final normalizedSec = sectionNumber.toString().trim().toUpperCase();
  return '$normalizedAct::$normalizedSec';
}

/// Immutable state snapshot for persisted statutory bookmarks.
@immutable
class BookmarkState {
  final List<BookmarkedSection> bookmarks;
  final Set<String> bookmarkedKeys;
  final bool isInitialized;
  final bool isLoading;
  final String? errorMessage;

  BookmarkState({
    List<BookmarkedSection> bookmarks = const <BookmarkedSection>[],
    Set<String>? bookmarkedKeys,
    this.isInitialized = false,
    this.isLoading = false,
    this.errorMessage,
  }) : bookmarks = List<BookmarkedSection>.unmodifiable(bookmarks),
       bookmarkedKeys = Set<String>.unmodifiable(
         bookmarkedKeys ??
             bookmarks
                 .map((b) => _bookmarkKey(b.actCode, b.sectionNumber))
                 .toSet(),
       );

  /// Checks whether BNS [sectionNumber] is bookmarked in O(1) time.
  bool isBookmarked(dynamic sectionNumber) {
    return isBookmarkedForAct(sectionNumber, 'bns');
  }

  /// Checks whether ([actCode], [sectionNumber]) is bookmarked in O(1) time.
  bool isBookmarkedForAct(dynamic sectionNumber, String actCode) {
    return bookmarkedKeys.contains(_bookmarkKey(actCode, sectionNumber));
  }

  /// Returns the BNS [BookmarkedSection] for [sectionNumber], or null if absent.
  BookmarkedSection? getBookmark(dynamic sectionNumber) {
    return getBookmarkForAct(sectionNumber, 'bns');
  }

  /// Returns the [BookmarkedSection] for ([actCode], [sectionNumber]), or null if absent.
  BookmarkedSection? getBookmarkForAct(dynamic sectionNumber, String actCode) {
    for (final item in bookmarks) {
      if (item.matches(actCode, sectionNumber)) return item;
    }
    return null;
  }

  BookmarkState copyWith({
    List<BookmarkedSection>? bookmarks,
    Set<String>? bookmarkedKeys,
    bool? isInitialized,
    bool? isLoading,
    String? errorMessage,
    bool clearError = false,
  }) {
    return BookmarkState(
      bookmarks: bookmarks ?? this.bookmarks,
      bookmarkedKeys: bookmarkedKeys,
      isInitialized: isInitialized ?? this.isInitialized,
      isLoading: isLoading ?? this.isLoading,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

/// Riverpod 3 notifier managing persisted statutory bookmarks across BNS, BNSS,
/// and BSA with optimistic updates, rollback on persistence failure, O(1) key
/// lookup, and [SerializedWriteQueue]-serialized writes.
class BookmarkNotifier extends Notifier<BookmarkState> {
  final SerializedWriteQueue _writeQueue = SerializedWriteQueue();

  @override
  BookmarkState build() => BookmarkState();

  /// Loads stored bookmarks defensively, skipping corrupt individual records.
  Future<void> initialize() async {
    state = state.copyWith(isLoading: true, clearError: true);
    await DebugLoading.hold();
    if (!ref.mounted) return;

    try {
      final rawJson = await ref
          .read(localStorageServiceProvider)
          .getString(StorageKeys.bookmarks);
      if (!ref.mounted) return;

      if (rawJson == null || rawJson.trim().isEmpty) {
        state = BookmarkState(isInitialized: true);
        return;
      }

      final decoded = jsonDecode(rawJson);
      if (decoded is List) {
        final validItems = <BookmarkedSection>[];
        final seenKeys = <String>{};
        for (final item in decoded) {
          if (item is Map<String, dynamic>) {
            try {
              final bookmark = BookmarkedSection.fromJson(item);
              final key = _bookmarkKey(
                bookmark.actCode,
                bookmark.sectionNumber,
              );
              if (seenKeys.add(key)) {
                validItems.add(bookmark);
              }
            } catch (_) {
              // Skip invalid individual records defensively.
            }
          }
        }
        state = BookmarkState(
          bookmarks: validItems,
          bookmarkedKeys: seenKeys,
          isInitialized: true,
        );
      } else {
        state = BookmarkState(isInitialized: true);
      }
    } catch (e) {
      if (!ref.mounted) return;
      state = BookmarkState(
        isInitialized: true,
        errorMessage: 'Failed to load bookmarks: $e',
      );
    }
  }

  /// Adds [bookmark] optimistically, prevents duplicates per `(actCode, sectionNumber)`,
  /// persists via [_writeQueue], and rolls back & rethrows on failure.
  Future<void> addBookmark(BookmarkedSection bookmark) async {
    if (!state.isInitialized) {
      await initialize();
      if (!ref.mounted) return;
    }

    if (state.isBookmarkedForAct(bookmark.sectionNumber, bookmark.actCode)) {
      return;
    }

    final previous = state;
    final nextList = <BookmarkedSection>[bookmark, ...state.bookmarks];
    final nextKeys = <String>{
      ...state.bookmarkedKeys,
      _bookmarkKey(bookmark.actCode, bookmark.sectionNumber),
    };
    state = state.copyWith(
      bookmarks: nextList,
      bookmarkedKeys: nextKeys,
      clearError: true,
    );

    return _writeQueue.enqueue(() async {
      try {
        await _persist();
      } catch (e) {
        if (ref.mounted) {
          state = previous.copyWith(
            errorMessage: 'Failed to save bookmark: $e',
          );
        }
        rethrow;
      }
    });
  }

  /// Removes the BNS bookmark for [sectionNumber].
  Future<void> removeBookmark(dynamic sectionNumber) {
    return removeBookmarkForAct(sectionNumber, 'bns');
  }

  /// Removes the bookmark for ([actCode], [sectionNumber]) optimistically,
  /// persists via [_writeQueue], and rolls back & rethrows on failure.
  Future<void> removeBookmarkForAct(
    dynamic sectionNumber,
    String actCode,
  ) async {
    if (!state.isInitialized) {
      await initialize();
      if (!ref.mounted) return;
    }

    if (!state.isBookmarkedForAct(sectionNumber, actCode)) {
      return;
    }

    final previous = state;
    final targetKey = _bookmarkKey(actCode, sectionNumber);
    final nextList = state.bookmarks
        .where((b) => !b.matches(actCode, sectionNumber))
        .toList();
    final nextKeys = Set<String>.from(state.bookmarkedKeys)..remove(targetKey);
    state = state.copyWith(
      bookmarks: nextList,
      bookmarkedKeys: nextKeys,
      clearError: true,
    );

    return _writeQueue.enqueue(() async {
      try {
        await _persist();
      } catch (e) {
        if (ref.mounted) {
          state = previous.copyWith(
            errorMessage: 'Failed to remove bookmark: $e',
          );
        }
        rethrow;
      }
    });
  }

  /// Toggles bookmark state for [bookmark]. Returns `true` if now saved,
  /// `false` if removed. Rethrows on persistence failure.
  Future<bool> toggleBookmark(BookmarkedSection bookmark) async {
    if (state.isBookmarkedForAct(bookmark.sectionNumber, bookmark.actCode)) {
      await removeBookmarkForAct(bookmark.sectionNumber, bookmark.actCode);
      return false;
    }
    await addBookmark(bookmark);
    return true;
  }

  Future<void> _persist() async {
    final jsonList = state.bookmarks.map((b) => b.toJson()).toList();
    final jsonStr = jsonEncode(jsonList);
    await ref
        .read(localStorageServiceProvider)
        .setString(StorageKeys.bookmarks, jsonStr);
  }
}

/// Global provider for persisted statutory bookmarks.
final bookmarkProvider = NotifierProvider<BookmarkNotifier, BookmarkState>(
  BookmarkNotifier.new,
);

/// Derived read-only provider grouping bookmarks strictly BNS -> BNSS -> BSA
/// in ascending numeric order within each group.
final groupedBookmarksProvider = Provider<Map<String, List<BookmarkedSection>>>(
  (ref) {
    final bookmarks = ref.watch(bookmarkProvider.select((s) => s.bookmarks));
    return BookmarkController.groupBookmarks(bookmarks);
  },
);

/// Derived O(1) lookup provider checking whether a section is bookmarked.
final isBookmarkedProvider =
    Provider.family<bool, ({String actCode, String sectionNumber})>((ref, key) {
      return ref.watch(
        bookmarkProvider.select(
          (s) => s.isBookmarkedForAct(key.sectionNumber, key.actCode),
        ),
      );
    });
