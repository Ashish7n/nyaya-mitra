import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/core_providers.dart';
import '../../../core/storage/local_storage_service.dart';
import '../../../core/storage/storage_keys.dart';
import '../models/history_item.dart';

/// Immutable state snapshot for persisted statutory viewing history.
@immutable
class HistoryState {
  final List<HistoryItem> history;
  final bool isInitialized;
  final bool isLoading;
  final String? errorMessage;

  HistoryState({
    List<HistoryItem> history = const <HistoryItem>[],
    this.isInitialized = false,
    this.isLoading = false,
    this.errorMessage,
  }) : history = List<HistoryItem>.unmodifiable(history);

  int get count => history.length;

  /// Returns the [HistoryItem] for ([actCode], [sectionNumber]), or null if absent.
  HistoryItem? getHistoryItem(dynamic sectionNumber, {String actCode = 'bns'}) {
    for (final item in history) {
      if (item.matches(actCode, sectionNumber)) return item;
    }
    return null;
  }

  HistoryState copyWith({
    List<HistoryItem>? history,
    bool? isInitialized,
    bool? isLoading,
    String? errorMessage,
    bool clearError = false,
  }) {
    return HistoryState(
      history: history ?? this.history,
      isInitialized: isInitialized ?? this.isInitialized,
      isLoading: isLoading ?? this.isLoading,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

/// Riverpod 3 notifier managing bounded, deduplicated statutory viewing history
/// backed by [localStorageServiceProvider] and [SerializedWriteQueue].
class HistoryNotifier extends Notifier<HistoryState> {
  static const int maxHistoryItems = 20;

  final SerializedWriteQueue _writeQueue = SerializedWriteQueue();

  @override
  HistoryState build() => HistoryState();

  /// Loads stored history defensively, deduplicating and capping at [maxHistoryItems].
  Future<void> initialize() async {
    state = state.copyWith(isLoading: true, clearError: true);

    try {
      final rawJson = await ref
          .read(localStorageServiceProvider)
          .getString(StorageKeys.recentHistory);
      if (!ref.mounted) return;

      if (rawJson == null || rawJson.trim().isEmpty) {
        state = HistoryState(isInitialized: true);
        return;
      }

      final decoded = jsonDecode(rawJson);
      if (decoded is List) {
        final validItems = <HistoryItem>[];
        for (final item in decoded) {
          if (item is Map<String, dynamic>) {
            try {
              final historyItem = HistoryItem.fromJson(item);
              if (!validItems.any(
                (h) =>
                    h.matches(historyItem.actCode, historyItem.sectionNumber),
              )) {
                validItems.add(historyItem);
                if (validItems.length >= maxHistoryItems) {
                  break;
                }
              }
            } catch (_) {
              // Skip invalid individual records defensively.
            }
          }
        }
        state = HistoryState(history: validItems, isInitialized: true);
      } else {
        state = HistoryState(isInitialized: true);
      }
    } catch (e) {
      if (!ref.mounted) return;
      state = HistoryState(
        isInitialized: true,
        errorMessage: 'Failed to load history: $e',
      );
    }
  }

  /// Records a section visit optimistically, moving duplicates to the top and
  /// capping at [maxHistoryItems]. Persists via [_writeQueue] and rolls back on failure.
  Future<void> recordVisit(HistoryItem item) async {
    if (!state.isInitialized) {
      await initialize();
      if (!ref.mounted) return;
    }

    final previous = state;
    final nextList = <HistoryItem>[
      item,
      ...state.history.where(
        (h) => !h.matches(item.actCode, item.sectionNumber),
      ),
    ];
    final capped = nextList.length > maxHistoryItems
        ? nextList.sublist(0, maxHistoryItems)
        : nextList;

    state = state.copyWith(history: capped, clearError: true);

    return _writeQueue.enqueue(() async {
      try {
        await _persist();
      } catch (e) {
        if (ref.mounted) {
          state = previous.copyWith(
            errorMessage: 'Failed to record history visit: $e',
          );
        }
        rethrow;
      }
    });
  }

  /// Clears all viewing history optimistically and rolls back on failure.
  Future<void> clearHistory() async {
    if (!state.isInitialized) {
      await initialize();
      if (!ref.mounted) return;
    }

    final previous = state;
    state = state.copyWith(history: const <HistoryItem>[], clearError: true);

    return _writeQueue.enqueue(() async {
      try {
        await _persist();
      } catch (e) {
        if (ref.mounted) {
          state = previous.copyWith(
            errorMessage: 'Failed to clear history: $e',
          );
        }
        rethrow;
      }
    });
  }

  Future<void> _persist() async {
    final jsonList = state.history.map((h) => h.toJson()).toList();
    final jsonStr = jsonEncode(jsonList);
    await ref
        .read(localStorageServiceProvider)
        .setString(StorageKeys.recentHistory, jsonStr);
  }
}

/// Global provider for persisted statutory viewing history.
final historyProvider = NotifierProvider<HistoryNotifier, HistoryState>(
  HistoryNotifier.new,
);
