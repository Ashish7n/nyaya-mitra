import 'boundary_editor.dart';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../account/providers/account_provider.dart';
import '../sections/services/approved_content.dart';
import '../sections/widgets/section_text_view.dart';
import 'admin_repository.dart';
import 'admin_widgets.dart';
import 'content_templates.dart';
import 'edit_content_sheet.dart';

class ContentEditorScreen extends ConsumerStatefulWidget {
  const ContentEditorScreen({
    super.key,
    required this.act,
    required this.section,
    required this.language,
  });
  final String act, section, language;
  @override
  ConsumerState<ContentEditorScreen> createState() => _ContentEditorState();
}

class _ContentPart {
  _ContentPart(this.kind, this.marker, this.text, [this.parent]);
  final int? parent;
  final String kind;
  String marker, text;
  Map<String, dynamic> toJson() => {
    'kind': kind,
    if (parent != null) 'parent': parent,
    'marker': marker,
    'text': text.trim(),
  };
}

class _ContentEditorState extends ConsumerState<ContentEditorScreen> {
  final reason = TextEditingController();
  final reasonForm = GlobalKey<FormState>();
  final parts = <_ContentPart>[];
  String heading = '', original = '';
  bool loading = true, saving = false, reviewing = false;
  bool hasLoaded = false;
  String? error;
  int? baseId;
  String get path =>
      'content/${Uri.encodeComponent(widget.act)}/${Uri.encodeComponent(widget.section)}/${widget.language}';
  Map<String, dynamic> get document => {
    'heading': heading.trim(),
    'blocks': parts.map((p) => p.toJson()).toList(),
  };
  bool get changed => hasLoaded && jsonEncode(document) != original;
  bool get dirty => changed || reason.text.trim().isNotEmpty;

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    reason.dispose();
    super.dispose();
  }

  Future<void> load() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final result = await ref.read(adminRepositoryProvider).get(path);
      if (!mounted) return;
      final provision = ApprovedProvision.fromDocument(
        result['document'],
        act: widget.act,
        section: widget.section,
        language: widget.language,
      );
      final loaded = [
        for (final block in provision.blocks)
          _ContentPart(block.kind, block.marker, block.text, block.parent),
      ];
      baseId = result['base_id'] as int?;
      heading = provision.heading;
      parts
        ..clear()
        ..addAll(loaded);
      original = jsonEncode(document);
      hasLoaded = true;
    } catch (e) {
      if (mounted) error = adminError(e);
    }
    if (mounted) setState(() => loading = false);
  }

  void renumber() {
    final previous = <Map<String, dynamic>>[];
    for (final part in parts) {
      part.marker = nextMarker(part.kind, previous);
      previous.add(part.toJson());
    }
  }

  void formatSelection(
    _ContentPart part,
    TextSelection selection,
    String kind,
  ) {
    final index = parts.indexOf(part);
    if (index < 0 || !selection.isValid || selection.end > part.text.length) {
      return;
    }
    final selected = selection.isCollapsed
        ? part.text
        : selection.textInside(part.text);
    final before = selection.isCollapsed
        ? ''
        : selection.textBefore(part.text).trimRight();
    final after = selection.isCollapsed
        ? ''
        : selection.textAfter(part.text).trimLeft();
    final numbered = const {'clause', 'subsection', 'subclause'}.contains(kind);
    final body = numbered
        ? selected.trim().replaceFirst(
            RegExp(r'^\((?:\d+[A-Za-z]?|[a-zA-Z]|[ivxlcdm]+)\)\s+'),
            '',
          )
        : selected.trim();
    if (body.isEmpty && !selection.isCollapsed) return;
    final replacement = [
      if (before.isNotEmpty) _ContentPart(part.kind, part.marker, before),
      _ContentPart(kind, '', body),
      if (after.isNotEmpty) _ContentPart('text', '', after),
    ];
    if (parts.length + replacement.length - 1 > 200) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('This section already has too many items to split.'),
        ),
      );
      return;
    }
    setState(() {
      parts.replaceRange(index, index + 1, replacement);
      final position = before.isEmpty ? index : index + 1;
      parts[position].marker = kind == part.kind && before.isEmpty
          ? part.marker
          : nextMarker(
              kind,
              parts.take(position).map((p) => p.toJson()).toList(),
            );
      error = null;
    });
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('Formatted as ${partLabel(kind).toLowerCase()}'),
          action: SnackBarAction(
            label: 'Undo',
            onPressed: () {
              if (!mounted ||
                  reviewing ||
                  saving ||
                  !parts.contains(replacement.first)) {
                return;
              }
              final start = parts.indexOf(replacement.first);
              for (var i = 0; i < replacement.length; i++) {
                if (start + i >= parts.length ||
                    parts[start + i] != replacement[i]) {
                  return;
                }
              }
              setState(() {
                parts.replaceRange(start, start + replacement.length, [part]);
              });
            },
          ),
        ),
      );
  }

  void typed() {
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    setState(() => error = null);
  }

  Future<void> addPart({int? at}) async {
    if (parts.length >= 200) return;
    final kind = await chooseContentTemplate(
      context,
      allowGroup: parts.length <= 197,
    );
    if (kind == null || !mounted) return;
    if (kind == 'group') {
      setState(() {
        parts.insertAll(at ?? parts.length, [
          for (final level in ['subsection', 'clause', 'subclause'])
            _ContentPart(level, '', ''),
        ]);
        renumber();
        error = null;
      });
      return;
    }
    setState(() {
      parts.insert(at ?? parts.length, _ContentPart(kind, '', ''));
      renumber();
      error = null;
    });
  }

  void partAction(_ContentPart part, String action) {
    final index = parts.indexOf(part);
    if (action == 'bounds') {
      adjust(index);
      return;
    }
    if (action == 'insert') {
      addPart(at: index + 1);
      return;
    }
    final previous = [...parts];
    final markers = parts.map((p) => p.marker).toList();
    setState(() {
      parts.removeAt(index);
      if (action == 'up') parts.insert(index - 1, part);
      if (action == 'down') parts.insert(index + 1, part);
      renumber();
    });
    if (action == 'remove') {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text('${partLabel(part.kind)} removed'),
            action: SnackBarAction(
              label: 'Undo',
              onPressed: () {
                if (!mounted) return;
                setState(() {
                  // Restore this item only; preserve any edits made after removal.
                  parts.insert(index.clamp(0, parts.length), part);
                  renumber();
                  if (parts.length == previous.length &&
                      List.generate(
                        parts.length,
                        (i) => identical(parts[i], previous[i]),
                      ).every((same) => same)) {
                    for (var i = 0; i < parts.length; i++) {
                      parts[i].marker = markers[i];
                    }
                  }
                });
              },
            ),
          ),
        );
    }
  }

  void review() {
    FocusManager.instance.primaryFocus?.unfocus();
    String? message;
    if (heading.trim().isEmpty) message = 'Add a section heading first.';
    if (parts.isEmpty) message = 'Add some content before reviewing.';
    if (parts.any((p) => p.text.trim().isEmpty)) {
      message = 'Complete the empty content items first.';
    }
    if (parts.fold<int>(0, (sum, p) => sum + p.text.trim().length) > 80000) {
      message = 'This section is too long. Please shorten the content.';
    }
    setState(() {
      error = message;
      if (message == null) reviewing = true;
    });
  }

  Future<void> submit() async {
    if (!reasonForm.currentState!.validate()) return;
    setState(() {
      saving = true;
      error = null;
    });
    try {
      await ref.read(adminRepositoryProvider).post(path, {
        'base_id': baseId,
        'reason': reason.text.trim(),
        'document': document,
      });
      if (!mounted) return;
      setState(() {
        original = jsonEncode(document);
        reason.clear();
        saving = false;
        reviewing = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Sent to Main Admin for review.')),
      );
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) Navigator.of(context).pop();
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          saving = false;
          error = adminError(e);
        });
      }
    }
  }

  Future<void> leave() async {
    if (saving) return;
    if (reviewing) {
      setState(() => reviewing = false);
      return;
    }
    final discard = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Discard your changes?'),
        content: const Text('This edit has not been submitted.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep editing'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Discard'),
          ),
        ],
      ),
    );
    if (discard == true && mounted) {
      setState(() {
        original = jsonEncode(document);
        reason.clear();
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) Navigator.pop(context);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final role = ref.watch(accountControllerProvider).profile?.role;
    if (role != 'admin' && role != 'content_admin') {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: Text('Administrator access required.')),
      );
    }
    final theme = Theme.of(context);
    return PopScope(
      canPop: !dirty && !saving && !reviewing,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) leave();
      },
      child: AdminScaffold(
        maxWidth: 1440,
        appBar: AppBar(
          title: Text(reviewing ? 'Review changes' : 'Edit section'),
          actions: [
            if (hasLoaded && !reviewing)
              TextButton.icon(
                onPressed: () => setState(
                  () => previewEnabled =
                      !(previewEnabled ??
                          MediaQuery.sizeOf(context).width >= 900),
                ),
                icon: const Icon(Icons.visibility_outlined, size: 18),
                label: Text(
                  (previewEnabled ?? MediaQuery.sizeOf(context).width >= 900)
                      ? 'Hide'
                      : 'Preview',
                ),
              ),

            Padding(
              padding: const EdgeInsets.only(right: 20),
              child: Center(
                child: Text(
                  reviewing ? '2 of 2' : '1 of 2',
                  style: theme.textTheme.labelMedium,
                ),
              ),
            ),
          ],
        ),
        bottomNavigationBar: !hasLoaded
            ? null
            : AdminFooter(
                child: FilledButton(
                  onPressed: saving || (!reviewing && !changed)
                      ? null
                      : reviewing
                      ? submit
                      : review,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    child: Text(
                      saving
                          ? 'Sending...'
                          : reviewing
                          ? 'Submit for approval'
                          : 'Review changes',
                    ),
                  ),
                ),
              ),
        body: loading
            ? const Center(child: CircularProgressIndicator())
            : !hasLoaded
            ? AdminMessage(
                title: 'Could not load this section',
                message: error ?? 'Please try again.',
                action: OutlinedButton(
                  onPressed: load,
                  child: const Text('Retry loading'),
                ),
              )
            : withPreview(
                Align(
                  alignment: Alignment.topCenter,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 720),
                    child: ListView(
                      key: PageStorageKey(reviewing ? 'review' : 'editing'),
                      padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
                      children: [
                        Text(
                          '${widget.act.toUpperCase()} / SECTION ${widget.section} / ${widget.language == 'te' ? 'TELUGU' : 'ENGLISH'}',
                          style: theme.textTheme.labelMedium?.copyWith(
                            letterSpacing: 1.1,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          reviewing
                              ? 'Check how readers will see it.'
                              : 'Select text to format it, or tap an opening tag to change its type.',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 20),
                        if (error != null)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 16),
                            child: Text(
                              error!,
                              style: TextStyle(color: theme.colorScheme.error),
                            ),
                          ),
                        if (reviewing) ...[
                          readerPreview(),
                          const SizedBox(height: 24),
                          Text(
                            'What did you change?',
                            style: theme.textTheme.titleMedium,
                          ),
                          const SizedBox(height: 6),
                          const Text(
                            'A short note helps Main Admin review your request.',
                          ),
                          const SizedBox(height: 12),
                          Form(
                            key: reasonForm,
                            child: TextFormField(
                              key: const Key('change_reason'),
                              controller: reason,
                              enabled: !saving,
                              minLines: 3,
                              maxLines: 6,
                              maxLength: 2000,
                              decoration: const InputDecoration(
                                hintText:
                                    'For example: corrected the heading and separated the clauses.',
                                counterText: '',
                              ),
                              validator: requiredText,
                              onChanged: (_) => setState(() {}),
                            ),
                          ),
                          const SizedBox(height: 12),
                          const AdminNotice(
                            'Readers will see these changes only after approval.',
                          ),
                          TextButton(
                            onPressed: saving
                                ? null
                                : () => setState(() => reviewing = false),
                            child: const Text('Back to editing'),
                          ),
                        ] else ...[
                          documentCard(
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                TextFormField(
                                  key: const Key('edit_heading'),
                                  initialValue: heading,
                                  maxLines: null,
                                  maxLength: 500,
                                  style: theme.textTheme.titleLarge?.copyWith(
                                    fontWeight: FontWeight.bold,
                                  ),
                                  decoration: const InputDecoration.collapsed(
                                    hintText: 'Section heading',
                                  ).copyWith(counterText: ''),
                                  onChanged: (value) {
                                    heading = value;
                                    typed();
                                  },
                                ),
                                const Divider(height: 28),
                                if (parts.isEmpty)
                                  const Padding(
                                    padding: EdgeInsets.symmetric(vertical: 24),
                                    child: Text(
                                      'Start with a paragraph or a numbered subsection.',
                                    ),
                                  ),
                                ...taggedParts(),
                              ],
                            ),
                          ),
                          const SizedBox(height: 16),
                          OutlinedButton.icon(
                            onPressed: parts.length >= 200
                                ? null
                                : () => addPart(),
                            icon: const Icon(Icons.add),
                            label: const Text('Add content'),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Numbering, indentation and colours are handled for you.',
                            textAlign: TextAlign.center,
                            style: theme.textTheme.bodySmall,
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
      ),
    );
  }

  bool? previewEnabled;
  Widget readerPreview() => documentCard(
    StatuteText(
      title: heading,
      text: '',
      blocks: parts
          .map((p) => ProvisionBlock(p.kind, p.marker, p.text, p.parent))
          .toList(),
      isDark: Theme.of(context).brightness == Brightness.dark,
      isTelugu: widget.language == 'te',
    ),
  );

  Widget withPreview(Widget editor) {
    final wide = MediaQuery.sizeOf(context).width >= 900;
    final visible = !reviewing && (previewEnabled ?? wide);
    return LayoutBuilder(
      builder: (context, size) {
        final preview = Material(
          color: Theme.of(context).colorScheme.surfaceContainerHighest,
          child: SingleChildScrollView(
            primary: false,
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Live preview',
                  style: Theme.of(context).textTheme.labelLarge,
                ),
                const SizedBox(height: 8),
                readerPreview(),
              ],
            ),
          ),
        );
        return Flex(
          direction: wide ? Axis.horizontal : Axis.vertical,
          children: [
            if (!wide && visible)
              SizedBox(height: size.maxHeight * .36, child: preview),
            Expanded(key: const ValueKey('editor-pane'), child: editor),
            if (wide && visible) Expanded(child: preview),
          ],
        );
      },
    );
  }

  Widget documentCard(Widget child) =>
      AdminCard(padding: const EdgeInsets.all(20), child: child);

  // Keep parents open until a sibling, a higher level or a new heading.
  // Standalone text returns to the subsection without starting a new number.
  Iterable<Widget> taggedParts() sync* {
    const levels = {
      'heading': 0,
      'subsection': 1,
      'clause': 2,
      'subclause': 3,
      'text': 2,
    };
    final open = <int>[];
    for (var i = 0; i < parts.length; i++) {
      final kind = parts[i].kind;
      final ceiling = parts[i].parent ?? levels[kind]! - 1;
      while (open.isNotEmpty && levels[parts[open.last].kind]! > ceiling) {
        final index = open.removeLast();
        yield closingTag(parts[index].kind, index);
      }
      yield partTile(parts[i], i);
      if (kind == 'heading' || kind == 'text') {
        yield closingTag(kind, null);
      } else {
        open.add(i);
      }
    }
    while (open.isNotEmpty) {
      final index = open.removeLast();
      yield closingTag(parts[index].kind, index);
    }
  }

  Future<void> adjust(int index) async {
    final rows = await moveBoundary(
      context,
      parts.map((p) => p.toJson()).toList(),
      index,
    );
    if (!mounted || rows == null) return;
    final old = [...parts];
    setState(() {
      parts
        ..clear()
        ..addAll(
          rows.map(
            (r) => _ContentPart(r['kind'], r['marker'], r['text'], r['parent']),
          ),
        );
    });
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: const Text('Tags moved'),
          action: SnackBarAction(
            label: 'Undo',
            onPressed: () {
              if (mounted && !reviewing && !saving) {
                setState(() {
                  parts
                    ..clear()
                    ..addAll(old);
                });
              }
            },
          ),
        ),
      );
  }

  Widget closingTag(String kind, int? index) {
    final indent = switch (kind) {
      'clause' => 12.0,
      'subclause' => 24.0,
      _ => 0.0,
    };
    return Padding(
      padding: EdgeInsets.only(left: indent, bottom: 8),
      child: InkWell(
        onTap: index == null ? null : () => adjust(index),
        child: Row(
          children: [
            Flexible(
              child: Text(
                '</$kind>',
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  fontFamily: 'Inter',
                  fontWeight: FontWeight.w600,
                  color: adminGold(context),
                ),
              ),
            ),
            if (index != null)
              const Padding(
                padding: EdgeInsets.all(8),
                child: Icon(Icons.open_with, size: 16),
              ),
          ],
        ),
      ),
    );
  }

  Widget partTile(_ContentPart part, int index) {
    final theme = Theme.of(context);
    final indent = part.kind == 'subclause'
        ? 24.0
        : part.kind == 'clause'
        ? 12.0
        : 0.0;
    return Padding(
      key: ObjectKey(part),
      padding: EdgeInsets.only(left: indent, bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (part.marker.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 12, right: 8),
              child: Text(
                part.marker,
                style: TextStyle(
                  color: theme.colorScheme.secondary,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          Expanded(
            child: InlineContentField(
              initial: part.text,
              kind: part.kind,
              onChanged: (value) {
                part.text = value;
                typed();
              },
              onFormat: (selection, kind) =>
                  formatSelection(part, selection, kind),
            ),
          ),
          PopupMenuButton<String>(
            tooltip: '${partLabel(part.kind)} options',
            icon: const Icon(Icons.more_horiz, size: 20),
            onSelected: (action) => partAction(part, action),
            itemBuilder: (_) => [
              if (ranks.containsKey(part.kind))
                const PopupMenuItem(
                  value: 'bounds',
                  child: Text('Move start or end'),
                ),
              if (parts.length < 200)
                const PopupMenuItem(value: 'insert', child: Text('Add below')),
              if (index > 0)
                const PopupMenuItem(value: 'up', child: Text('Move up')),
              if (index < parts.length - 1)
                const PopupMenuItem(value: 'down', child: Text('Move down')),
              const PopupMenuItem(value: 'remove', child: Text('Remove')),
            ],
          ),
        ],
      ),
    );
  }
}
