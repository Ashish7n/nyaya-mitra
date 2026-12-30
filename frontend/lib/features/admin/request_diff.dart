import 'package:diff_match_patch/diff_match_patch.dart';
import 'package:flutter/material.dart';
import 'admin_widgets.dart';
import '../sections/services/approved_content.dart' show parseStatuteText;

// Match whole words across the document. An inserted paragraph must not
// cause all following paragraphs to be paired with the wrong original.
List<Diff> wordChanges(String before, String after) {
  final ids = <String, int>{};
  final words = [''];
  final pattern = RegExp(r'\s+|[\p{L}\p{M}\p{N}]+|.', unicode: true);
  String encode(String text) {
    final codes = <int>[];
    for (final match in pattern.allMatches(text)) {
      final token = match[0]!;
      codes.add(
        ids.putIfAbsent(token, () {
          words.add(token);
          return words.length - 1;
        }),
      );
    }
    return String.fromCharCodes(codes);
  }

  final old = encode(before), next = encode(after);
  if (words.length >= 0xd800) {
    return [Diff(DIFF_DELETE, before), Diff(DIFF_INSERT, after)];
  }
  return [
    for (final d in diff(old, next, checklines: false, timeout: 0.2))
      Diff(d.operation, d.text.codeUnits.map((i) => words[i]).join()),
  ];
}

String reviewBody(Map document) {
  final parents = <int, String>{};
  final lines = <String>[];
  const ranks = {'subsection': 1, 'clause': 2, 'subclause': 3};
  for (final row in document['blocks'] as List) {
    final kind = row['kind'] as String;
    final rank = ranks[kind];
    final parent =
        row['parent'] as int? ?? (kind == 'text' ? 1 : (rank ?? 1) - 1);
    parents.removeWhere((level, _) => level > parent);
    final marker = row['marker'] ?? '';
    final label = '${partLabel(kind)} $marker'.trim();
    final path = [...parents.values, label].join(' â€º ');
    lines.add('$path\n${row['text']}');
    if (rank != null) parents[rank] = label;
  }
  return lines.join('\n\n');
}

class RequestDiff extends StatelessWidget {
  const RequestDiff({super.key, required this.before, required this.after});
  final Map before, after;
  @override
  Widget build(BuildContext context) {
    final blocks = before['blocks'] as List;
    final bundled =
        blocks.length == 1 &&
        blocks.first['kind'] == 'text' &&
        (after['blocks'] as List).length > 1;
    final old = reviewBody(
      bundled
          ? {
              'blocks': [
                for (final block in parseStatuteText(blocks.first['text']))
                  {
                    'kind': block.kind,
                    'marker': block.marker,
                    'text': block.text,
                  },
              ],
            }
          : before,
    );
    final next = reviewBody(after);
    final headingChanged = before['heading'] != after['heading'];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Proposed changes', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 12),
        if (headingChanged)
          _Comparison('Section heading', before['heading'], after['heading']),
        if (old != next) _Comparison('Section content', old, next),
        if (!headingChanged && old == next)
          const Text('No wording or structure changes detected.'),
        const SizedBox(height: 16),
      ],
    );
  }
}

class _Comparison extends StatefulWidget {
  const _Comparison(this.label, this.before, this.after);
  final String label, before, after;
  @override
  State<_Comparison> createState() => _ComparisonState();
}

// Keep separate edits separate, with at most six unchanged words on each side.
// Unchanged text stays neutral; it is never labelled as added or removed.
List<List<Diff>> changePassages(List<Diff> changes, {int contextWords = 6}) {
  final result = <List<Diff>>[];
  var current = <Diff>[];
  for (var i = 0; i < changes.length; i++) {
    final d = changes[i];
    if (d.operation != DIFF_EQUAL) {
      current.add(d);
      continue;
    }
    final words = RegExp(r'\S+\s*').allMatches(d.text).toList();
    final hasBefore = current.any((x) => x.operation != DIFF_EQUAL);
    final hasAfter = changes.skip(i + 1).any((x) => x.operation != DIFF_EQUAL);
    if (!hasBefore && !hasAfter) continue;
    if (hasBefore && hasAfter && words.length <= contextWords * 2) {
      current.add(d);
      continue;
    }
    if (hasBefore) {
      final end = words.length > contextWords
          ? words[contextWords - 1].end
          : d.text.length;
      current.add(
        Diff(
          DIFF_EQUAL,
          d.text.substring(0, end) + (end < d.text.length ? ' …' : ''),
        ),
      );
      result.add(current);
      current = [];
    }
    if (hasAfter) {
      final start = words.length > contextWords
          ? words[words.length - contextWords].start
          : 0;
      current.add(
        Diff(DIFF_EQUAL, (start > 0 ? '… ' : '') + d.text.substring(start)),
      );
    }
  }
  if (current.any((x) => x.operation != DIFF_EQUAL)) result.add(current);
  return result;
}

class _ComparisonState extends State<_Comparison> {
  bool expanded = false;
  @override
  Widget build(BuildContext context) {
    final changes = wordChanges(widget.before, widget.after);
    final passages = expanded ? [changes] : changePassages(changes);
    final hasContext = changes.any((d) => d.operation == DIFF_EQUAL);
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(widget.label, style: Theme.of(context).textTheme.titleMedium),
          if (hasContext)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                style: TextButton.styleFrom(
                  foregroundColor: adminGold(context),
                  backgroundColor: Theme.of(context).colorScheme.surface,
                  side: BorderSide(
                    color: Theme.of(context).colorScheme.outline,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                ),
                onPressed: () => setState(() => expanded = !expanded),
                child: Text(
                  expanded ? 'Show changes only' : 'Show full context',
                ),
              ),
            ),
          Wrap(
            spacing: 16,
            children: [
              if (changes.any((d) => d.operation == DIFF_DELETE))
                Text(
                  '− Removed',
                  style: TextStyle(color: adminDanger(context)),
                ),
              if (changes.any((d) => d.operation == DIFF_INSERT))
                Text('+ Added', style: TextStyle(color: adminSuccess(context))),
            ],
          ),
          for (var i = 0; i < passages.length; i++)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: AdminCard(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (passages.length > 1) ...[
                      Text(
                        'Change ${i + 1}',
                        style: Theme.of(context).textTheme.labelMedium
                            ?.copyWith(
                              color: adminGold(context),
                              letterSpacing: 1.1,
                            ),
                      ),
                      const SizedBox(height: 8),
                    ],
                    SelectableText.rich(
                      TextSpan(
                        children: [
                          for (final d in passages[i])
                            TextSpan(
                              text: d.text,
                              style: d.operation == DIFF_EQUAL
                                  ? null
                                  : TextStyle(
                                      color: d.operation == DIFF_INSERT
                                          ? adminSuccess(context)
                                          : adminDanger(context),
                                      backgroundColor:
                                          (d.operation == DIFF_INSERT
                                                  ? adminSuccess(context)
                                                  : adminDanger(context))
                                              .withValues(alpha: .12),
                                      decorationColor:
                                          d.operation == DIFF_INSERT
                                          ? adminSuccess(context)
                                          : adminDanger(context),
                                      decorationThickness: 1.5,
                                      fontWeight: FontWeight.w600,
                                      decoration: d.operation == DIFF_INSERT
                                          ? TextDecoration.underline
                                          : TextDecoration.lineThrough,
                                    ),
                            ),
                        ],
                      ),
                      style: Theme.of(
                        context,
                      ).textTheme.bodyMedium?.copyWith(height: 1.6),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
