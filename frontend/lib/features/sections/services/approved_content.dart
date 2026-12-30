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
  const ProvisionBlock(this.kind, this.marker, this.text, [this.parent]);
  final int? parent;

  final String kind;
  final String marker;
  final String text;
}

class ApprovedProvision {
  const ApprovedProvision(this.heading, this.blocks);

  factory ApprovedProvision.fromDocument(
    Map document, {
    required String act,
    required String section,
    required String language,
  }) {
    final rows = document['blocks'] as List;
    final blocks = <ProvisionBlock>[
      for (final row in rows)
        if (rows.length == 1 &&
            row['kind'] == 'text' &&
            row['parent'] == null &&
            row['marker'] == '')
          ...parseStatuteText(row['text'])
        else
          ProvisionBlock(
            row['kind'],
            row['marker'],
            row['text'],
            row['parent'],
          ),
    ];
    if (act.toLowerCase() == 'bns' &&
        section == '1' &&
        language == 'en' &&
        blocks.every((block) => block.parent == null)) {
      _separateSubsectionFiveNotes(blocks);
    }
    return ApprovedProvision(document['heading'], blocks);
  }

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
        ): ApprovedProvision.fromDocument(
          row['document'],
          act: row['act'],
          section: row['section_number'],
          language: row['language'],
        ),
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

// Only split original statute text at line starts or a heading dash.
List<ProvisionBlock> parseStatuteText(String body) {
  final matches = RegExp(
    r'(?:^|[\n—–])[ \t]*(\(\d+[A-Za-z]?\)|\([a-zA-Z]\)|\([ivxlcdm]{2,}\))(?=\s+\S)',
  ).allMatches(body).toList();
  if (matches.isEmpty || matches.length >= 200) {
    return [ProvisionBlock('text', '', body)];
  }
  final result = <ProvisionBlock>[];
  int start(RegExpMatch m) => m.end - m[1]!.length;
  final intro = body.substring(0, start(matches.first)).trim();
  if (intro.isNotEmpty) result.add(ProvisionBlock('text', '', intro));
  String lastClause = '';
  for (var i = 0; i < matches.length; i++) {
    final match = matches[i];
    final marker = match[1]!;
    final end = i + 1 < matches.length ? start(matches[i + 1]) : body.length;
    final text = body.substring(match.end, end).trim();
    final label = marker.substring(1, marker.length - 1);
    String kind;
    if (RegExp(r'^\d').hasMatch(label)) {
      kind = 'subsection';
      lastClause = '';
    } else if (label.length > 1 ||
        (label == 'i' && lastClause.isNotEmpty && lastClause != 'h')) {
      kind = 'subclause';
    } else {
      kind = 'clause';
      lastClause = label;
    }
    result.add(ProvisionBlock(kind, marker, text));
  }
  return result;
}

// BNS 1(5) has two unnumbered paragraphs after clause (c).
void _separateSubsectionFiveNotes(List<ProvisionBlock> loaded) {
  var inFive = false;
  for (var i = 0; i < loaded.length; i++) {
    final item = loaded[i];
    if (item.kind == 'subsection') inFive = item.marker == '(5)';
    if (!inFive || item.kind != 'clause' || item.marker != '(c)') continue;
    final paragraphs = item.text.split(
      RegExp(r'\n\s*(?=Explanation\.|Illustration\.)'),
    );
    if (paragraphs.length < 2 ||
        !paragraphs.first.trimRight().endsWith('located in India.')) {
      return;
    }
    loaded[i] = ProvisionBlock(
      item.kind,
      item.marker,
      paragraphs.first.trimRight(),
    );
    loaded.insertAll(
      i + 1,
      paragraphs.skip(1).map((text) => ProvisionBlock('text', '', text.trim())),
    );
    return;
  }
}
