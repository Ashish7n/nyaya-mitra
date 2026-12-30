import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/legacy.dart';

import '../../../core/network/api_client.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/storage/local_storage_service.dart';

final approvedContentProvider = ChangeNotifierProvider<ApprovedContent>(
  (ref) => ApprovedContent(
    ref.watch(apiClientProvider),
    ref.watch(localStorageServiceProvider),
  ),
);

class ProvisionBlock {
  const ProvisionBlock(this.kind, this.marker, this.text);

  final String kind;
  final String marker;
  final String text;
}

class ApprovedProvision {
  const ApprovedProvision(this.heading, this.blocks);

  final String heading;
  final List<ProvisionBlock> blocks;
}

class ApprovedContent extends ChangeNotifier with WidgetsBindingObserver {
  ApprovedContent(this._api, this._storage);

  final ApiClient _api;
  final LocalStorageService _storage;
  String get _storageKey => 'approved_provisions_v1:${_api.config.baseUrl}';
  Map<String, ApprovedProvision> _provisions = {};
  Timer? _timer;
  bool _started = false;
  bool _syncing = false;
  bool _disposed = false;

  static String _key(String act, String section, String language) =>
      '$act:${section.toUpperCase()}:$language';

  ApprovedProvision? get(String act, Object section, String language) =>
      _provisions[_key(act, section.toString(), language)];

  Map<String, ApprovedProvision> _decode(List<dynamic> rows) {
    return {
      for (final row in rows.cast<Map<String, dynamic>>())
        _key(
          row['act'] as String,
          row['section_number'] as String,
          row['language'] as String,
        ): ApprovedProvision(row['document']['heading'] as String, [
          for (final block in row['document']['blocks'] as List<dynamic>)
            ProvisionBlock(
              block['kind'] as String,
              block['marker'] as String,
              block['text'] as String,
            ),
        ]),
    };
  }

  Future<void> start() async {
    if (_started || _disposed) return;
    _started = true;
    try {
      final cached = await _storage.getString(_storageKey);
      if (_disposed) return;
      if (cached != null) {
        _provisions = _decode(jsonDecode(cached) as List<dynamic>);
        notifyListeners();
      }
    } on Exception {
      // Bundled provisions remain readable if the cache cannot be loaded.
    } on TypeError {
      // Ignore records written by an incompatible cache format.
    }
    if (_disposed) return;
    WidgetsBinding.instance.addObserver(this);
    _startPolling();
  }

  void _startPolling() {
    _timer?.cancel();
    unawaited(sync());
    _timer = Timer.periodic(
      const Duration(minutes: 2),
      (_) => unawaited(sync()),
    );
  }

  Future<void> sync() async {
    if (!_started || _syncing || _disposed) return;
    _syncing = true;
    try {
      final rows = await _api.get<List<dynamic>>(
        '/api/v1/content/approved',
        fromJson: (json) => json as List<dynamic>,
      );
      final provisions = _decode(rows);
      if (_disposed) return;
      if (!await _storage.setString(_storageKey, jsonEncode(rows))) return;
      if (_disposed) return;
      _provisions = provisions;
      notifyListeners();
    } on Exception {
      // Keep the last complete snapshot when the server or storage is unavailable.
    } on TypeError {
      // Keep the last complete snapshot if a response is incompatible.
    } finally {
      _syncing = false;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _startPolling();
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      _timer?.cancel();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
}
