import '../../../core/config/debug_loading.dart';
import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import '../../../core/storage/local_storage_service.dart';
import '../../../core/storage/storage_keys.dart';
import '../models/bookmarked_section.dart';

/// Controller responsible for managing persisted statutory section bookmarks
/// across BNS, BNSS, and BSA.
///
/// Features:
/// - Reactive state management via [ChangeNotifier]
/// - Safe local persistence backed by [LocalStorageService]
/// - Defends against malformed JSON and corrupted records
/// - Prevents duplicate entries per (actCode, sectionNumber)
/// - Grouped BNS -> BNSS -> BSA projection with ascending numeric section order
/// - Serialized write queue to prevent race conditions during rapid user taps
/// - Reverts in-memory state on persistence failures and reports errors
class BookmarkController extends ChangeNotifier {
  final LocalStorageService _storageService;

  List<BookmarkedSection> _bookmarks = [];
  Set<String> _bookmarkedKeys = {};

  bool _isInitialized = false;
  bool _isLoading = false;
  String? _errorMessage;

  // Serialized queue for write operations to prevent race conditions
  Future<void> _writeQueue = Future.value();

  BookmarkController({LocalStorageService? storageService})
    : _storageService = storageService ?? LocalStorageService();

  static String _bookmarkKey(String actCode, dynamic sectionNumber) {
    final normalizedAct = actCode.trim().isNotEmpty
        ? actCode.trim().toLowerCase()
        : 'bns';
    final normalizedSec = sectionNumber.toString().trim().toUpperCase();
    return '$normalizedAct::$normalizedSec';
  }

  /// Unmodifiable view of currently loaded bookmarks, ordered by recency.
  List<BookmarkedSection> get bookmarks => List.unmodifiable(_bookmarks);

  /// Groups and sorts [items] strictly BNS -> BNSS -> BSA with ascending
  /// numeric ordering inside every non-empty law group.
  static Map<String, List<BookmarkedSection>> groupBookmarks(
    List<BookmarkedSection> items,
  ) {
    final result = <String, List<BookmarkedSection>>{};
    for (final act in kStatuteGroupOrder) {
      final matching =
          items.where((b) => b.actCode.trim().toLowerCase() == act).toList()
            ..sort(
              (a, b) =>
                  compareSectionIdentifiers(a.sectionNumber, b.sectionNumber),
            );
      if (matching.isNotEmpty) {
        result[act] = List<BookmarkedSection>.unmodifiable(matching);
      }
    }
    return Map<String, List<BookmarkedSection>>.unmodifiable(result);
  }

  /// Non-empty bookmark groups ordered strictly BNS -> BNSS -> BSA,
  /// with each group's sections sorted numerically in ascending order.
  Map<String, List<BookmarkedSection>> get groupedBookmarks =>
      groupBookmarks(_bookmarks);

  /// True once local storage has been read.
  bool get isInitialized => _isInitialized;

  /// True while an asynchronous operation is in progress.
  bool get isLoading => _isLoading;

  /// Message describing the last error that occurred, or null.
  String? get errorMessage => _errorMessage;

  /// Checks whether BNS [sectionNumber] is currently bookmarked in O(1) time.
  bool isBookmarked(covariant dynamic sectionNumber) {
    return isBookmarkedForAct(sectionNumber, 'bns');
  }

  /// Checks whether ([actCode], [sectionNumber]) is currently bookmarked in O(1) time.
  bool isBookmarkedForAct(covariant dynamic sectionNumber, String actCode) {
    return _bookmarkedKeys.contains(_bookmarkKey(actCode, sectionNumber));
  }

  /// Returns the BNS [BookmarkedSection] for [sectionNumber], or null if absent.
  BookmarkedSection? getBookmark(covariant dynamic sectionNumber) {
    return getBookmarkForAct(sectionNumber, 'bns');
  }

  /// Returns the [BookmarkedSection] for ([actCode], [sectionNumber]), or null if absent.
  BookmarkedSection? getBookmarkForAct(
    covariant dynamic sectionNumber,
    String actCode,
  ) {
    for (final item in _bookmarks) {
      if (item.matches(actCode, sectionNumber)) return item;
    }
    return null;
  }

  /// Explicitly initializes and loads stored bookmarks from local storage.
  ///
  /// Defensively handles empty storage or malformed payloads,
  /// preserving any valid entries when individual records are corrupt.
  Future<void> initialize() async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();
    await DebugLoading.hold();

    try {
      final rawJson = await _storageService.getString(StorageKeys.bookmarks);
      if (rawJson == null || rawJson.trim().isEmpty) {
        _bookmarks = [];
        _bookmarkedKeys = {};
      } else {
        final decoded = jsonDecode(rawJson);
        if (decoded is List) {
          final List<BookmarkedSection> validItems = [];
          final Set<String> seenKeys = {};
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
                // Skip invalid individual item defensively to preserve valid ones
              }
            }
          }
          _bookmarks = validItems;
          _bookmarkedKeys = seenKeys;
        } else {
          // If stored value is not a list, reset to empty
          _bookmarks = [];
          _bookmarkedKeys = {};
        }
      }
      _isInitialized = true;
      _isLoading = false;
      notifyListeners();
    } catch (e) {
      // Catch any unexpected parse or storage read exception
      _bookmarks = [];
      _bookmarkedKeys = {};
      _isInitialized = true;
      _isLoading = false;
      _errorMessage = 'Failed to load bookmarks: $e';
      notifyListeners();
    }
  }

  /// Serializes write operations so rapid consecutive actions
  /// cannot cause stale writes to overwrite newer bookmark state.
  Future<T> _enqueueWrite<T>(Future<T> Function() operation) async {
    final previous = _writeQueue;
    final completer = Completer<void>();
    _writeQueue = completer.future;

    try {
      await previous;
      return await operation();
    } finally {
      completer.complete();
    }
  }

  /// Adds a new [bookmark] to storage.
  ///
  /// Prevents duplicates per (actCode, sectionNumber). If persistence fails,
  /// rolls back in-memory state, sets [errorMessage], notifies listeners,
  /// and throws [StorageException].
  Future<void> addBookmark(BookmarkedSection bookmark) async {
    if (!_isInitialized) {
      await initialize();
    }

    if (isBookmarkedForAct(bookmark.sectionNumber, bookmark.actCode)) {
      return; // Already bookmarked, avoid duplicate
    }

    final previousBookmarks = List<BookmarkedSection>.from(_bookmarks);
    final previousKeys = Set<String>.from(_bookmarkedKeys);

    // Optimistically update in-memory state for immediate UI reaction
    _bookmarks.insert(0, bookmark);
    _bookmarkedKeys.add(_bookmarkKey(bookmark.actCode, bookmark.sectionNumber));
    _errorMessage = null;
    notifyListeners();

    return _enqueueWrite(() async {
      try {
        await _persist();
      } catch (e) {
        // Rollback on failure
        _bookmarks = previousBookmarks;
        _bookmarkedKeys = previousKeys;
        _errorMessage = 'Failed to save bookmark: $e';
        notifyListeners();
        rethrow;
      }
    });
  }

  /// Removes the BNS bookmark for [sectionNumber] from storage.
  Future<void> removeBookmark(covariant dynamic sectionNumber) {
    return removeBookmarkForAct(sectionNumber, 'bns');
  }

  /// Removes the bookmark for ([actCode], [sectionNumber]) from storage.
  ///
  /// If persistence fails, rolls back in-memory state, sets [errorMessage],
  /// notifies listeners, and throws [StorageException].
  Future<void> removeBookmarkForAct(
    covariant dynamic sectionNumber,
    String actCode,
  ) async {
    if (!_isInitialized) {
      await initialize();
    }

    if (!isBookmarkedForAct(sectionNumber, actCode)) {
      return; // Not bookmarked
    }

    final previousBookmarks = List<BookmarkedSection>.from(_bookmarks);
    final previousKeys = Set<String>.from(_bookmarkedKeys);

    final targetKey = _bookmarkKey(actCode, sectionNumber);
    // Optimistically update in-memory state for immediate UI reaction
    _bookmarks.removeWhere((b) => b.matches(actCode, sectionNumber));
    _bookmarkedKeys.remove(targetKey);
    _errorMessage = null;
    notifyListeners();

    return _enqueueWrite(() async {
      try {
        await _persist();
      } catch (e) {
        // Rollback on failure
        _bookmarks = previousBookmarks;
        _bookmarkedKeys = previousKeys;
        _errorMessage = 'Failed to remove bookmark: $e';
        notifyListeners();
        rethrow;
      }
    });
  }

  /// Toggles the bookmark status for [bookmark].
  ///
  /// Returns `true` if the section is now bookmarked, or `false` if removed.
  /// Throws [StorageException] if local persistence fails.
  Future<bool> toggleBookmark(BookmarkedSection bookmark) async {
    if (isBookmarkedForAct(bookmark.sectionNumber, bookmark.actCode)) {
      await removeBookmarkForAct(bookmark.sectionNumber, bookmark.actCode);
      return false;
    } else {
      await addBookmark(bookmark);
      return true;
    }
  }

  /// Serializes and writes current bookmarks to local storage.
  Future<void> _persist() async {
    final jsonList = _bookmarks.map((b) => b.toJson()).toList();
    final jsonStr = jsonEncode(jsonList);
    await _storageService.setString(StorageKeys.bookmarks, jsonStr);
  }
}
