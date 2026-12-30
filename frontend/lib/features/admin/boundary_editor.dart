import 'package:flutter/material.dart';
import 'admin_widgets.dart';

const ranks = {'subsection': 1, 'clause': 2, 'subclause': 3};

class Passage {
  Passage(this.kind, this.marker, this.start, this.end);
  final String kind, marker;
  final int start;
  int end;
}

class SectionRanges {
  final spans = <Passage>[];
  final text = StringBuffer();
  SectionRanges(List<Map<String, dynamic>> rows) {
    final open = <Passage>[];
    for (final row in rows) {
      final kind = row['kind'] as String;
      final ceiling =
          row['parent'] as int? ??
          (kind == 'text' ? 1 : (ranks[kind] ?? 1) - 1);
      while (open.isNotEmpty && ranks[open.last.kind]! > ceiling) {
        open.removeLast().end = text.length;
      }
      if (text.isNotEmpty) text.write('\n\n');
      final start = text.length;
      text.write(row['text']);
      if (kind != 'text') {
        final span = Passage(kind, row['marker'], start, text.length);
        spans.add(span);
        if (kind != 'heading') open.add(span);
      }
    }
    for (final span in open) {
      span.end = text.length;
    }
  }

  List<Map<String, dynamic>> resize(Passage target, TextSelection range) {
    final body = text.toString();
    if (!range.isValid ||
        range.isCollapsed ||
        range.textInside(body).trim().isEmpty) {
      throw const FormatException('Select the entire passage first.');
    }
    final updated = [
      for (final s in spans)
        if (s == target)
          Passage(s.kind, s.marker, range.start, range.end)
        else
          s,
    ];
    updated.sort((a, b) => a.start.compareTo(b.start));
    final cuts = {
      0,
      body.length,
      for (final s in updated) ...[s.start, s.end],
    }.toList()..sort();
    final result = <Map<String, dynamic>>[];
    for (var i = 0; i < cuts.length - 1; i++) {
      final start = cuts[i], end = cuts[i + 1];
      final inside = updated
          .where((s) => s.start <= start && s.end >= end)
          .toList();
      for (var j = 1; j < inside.length; j++) {
        final outer = inside[j - 1], inner = inside[j];
        if (inner.start == outer.start ||
            inner.end > outer.end ||
            (ranks[inner.kind] ?? 0) <= (ranks[outer.kind] ?? 0)) {
          throw const FormatException(
            'Tags would overlap. Keep each child inside its parent and siblings separate.',
          );
        }
      }
      final value = body.substring(start, end).trim();
      final begins = inside.isNotEmpty && inside.last.start == start;
      if (value.isEmpty) {
        if (begins) {
          throw const FormatException(
            'Each opening tag needs text before its first child.',
          );
        }
        continue;
      }
      final kind = begins ? inside.last.kind : 'text';
      final parentCount = inside.length - (begins ? 1 : 0);
      result.add({
        'kind': kind,
        'marker': begins ? inside.last.marker : '',
        'text': value,
        'parent': parentCount == 0 ? 0 : ranks[inside[parentCount - 1].kind],
      });
    }
    if (result.length > 200 ||
        result.any((row) => row['text'].length > 20000)) {
      throw const FormatException(
        'This selection exceeds the section size limit.',
      );
    }
    return result;
  }
}

Future<List<Map<String, dynamic>>?> moveBoundary(
  BuildContext context,
  List<Map<String, dynamic>> rows,
  int index,
) async {
  final document = SectionRanges(rows);
  final target =
      document.spans[rows.take(index).where((r) => r['kind'] != 'text').length];
  final controller = TextEditingController(text: document.text.toString())
    ..selection = TextSelection(
      baseOffset: target.start,
      extentOffset: target.end,
    );
  String? error;
  final route = MaterialPageRoute<List<Map<String, dynamic>>>(
    builder: (context) => StatefulBuilder(
      builder: (context, refresh) {
        void apply(TextSelection selection) {
          try {
            Navigator.pop(context, document.resize(target, selection));
          } on FormatException catch (e) {
            refresh(() => error = e.message);
          }
        }

        return AdminScaffold(
          appBar: AppBar(title: Text('Move ${target.kind} ${target.marker}')),
          body: SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  const Text(
                    'Select the full passage, or tap where the tag should go and choose Start here or End here.',
                  ),
                  Expanded(
                    child: TextField(
                      controller: controller,
                      readOnly: true,
                      showCursor: true,
                      autofocus: true,
                      expands: true,
                      maxLines: null,
                      textAlignVertical: TextAlignVertical.top,
                      style: const TextStyle(height: 1.6, fontSize: 16),
                    ),
                  ),
                  if (error != null)
                    Text(
                      error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  Wrap(
                    children: [
                      TextButton(
                        onPressed: () {
                          final pos = controller.selection.start;
                          if (pos >= 0 && pos < target.end) {
                            apply(
                              TextSelection(
                                baseOffset: pos,
                                extentOffset: target.end,
                              ),
                            );
                          } else {
                            refresh(
                              () => error = 'Choose a point before the end.',
                            );
                          }
                        },
                        child: const Text('Start here'),
                      ),
                      TextButton(
                        onPressed: () {
                          final pos = controller.selection.end;
                          if (pos > target.start) {
                            apply(
                              TextSelection(
                                baseOffset: target.start,
                                extentOffset: pos,
                              ),
                            );
                          } else {
                            refresh(
                              () => error = 'Choose a point after the start.',
                            );
                          }
                        },
                        child: const Text('End here'),
                      ),
                      FilledButton(
                        onPressed: () => apply(controller.selection),
                        child: const Text('Use selection'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    ),
  );
  final result = await Navigator.push(context, route);
  await route.completed;
  controller.dispose();
  return result;
}
