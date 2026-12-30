import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/network/api_exceptions.dart';
import '../account/providers/account_provider.dart';
import '../sections/services/approved_content.dart';
import '../sections/widgets/section_text_view.dart';
import 'admin_repository.dart';
import 'content_templates.dart';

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

class _EditorBlock {
  _EditorBlock(this.kind, this.marker, String text)
    : text = TextEditingController(text: text);
  final String kind;
  String marker;
  final TextEditingController text;
  Map<String, dynamic> toJson() => {
    'kind': kind,
    'marker': marker,
    'text': text.text.trim(),
  };
}

class _ContentEditorState extends ConsumerState<ContentEditorScreen> {
  final heading = TextEditingController();
  final reason = TextEditingController();
  final blocks = <_EditorBlock>[];
  final form = GlobalKey<FormState>();
  bool loading = true, saving = false, dirty = false;
  bool hasLoaded = false;
  String? error;
  int? baseId;
  String get path =>
      'content/${Uri.encodeComponent(widget.act)}/${Uri.encodeComponent(widget.section)}/${widget.language}';

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    heading.dispose();
    reason.dispose();
    for (final block in blocks) {
      block.text.dispose();
    }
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
      baseId = result['base_id'] as int?;
      heading.text = result['document']['heading'] as String;
      for (final row in result['document']['blocks'] as List) {
        blocks.add(_EditorBlock(row['kind'], row['marker'], row['text']));
      }
      hasLoaded = true;
    } catch (e) {
      if (mounted) error = adminError(e);
    }
    if (mounted) setState(() => loading = false);
  }

  void renumber() {
    final previous = <Map<String, dynamic>>[];
    for (final block in blocks) {
      block.marker = nextMarker(block.kind, previous);
      previous.add(block.toJson());
    }
    dirty = true;
  }

  void add(String kind) {
    setState(() {
      blocks.add(
        _EditorBlock(
          kind,
          nextMarker(kind, blocks.map((b) => b.toJson()).toList()),
          '',
        ),
      );
      dirty = true;
    });
  }

  Future<void> submit() async {
    if (!form.currentState!.validate()) return;
    if (blocks.isEmpty) {
      setState(() => error = 'Add at least one content block.');
      return;
    }
    setState(() {
      saving = true;
      error = null;
    });
    try {
      await ref.read(adminRepositoryProvider).post(path, {
        'base_id': baseId,
        'reason': reason.text.trim(),
        'document': {
          'heading': heading.text.trim(),
          'blocks': blocks.map((b) => b.toJson()).toList(),
        },
      });
      if (!mounted) return;
      setState(() {
        dirty = false;
        saving = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Request sent for Main Admin approval.')),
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

  Future<void> confirmLeave() async {
    if (saving) return;
    final leave = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Discard this draft?'),
        content: const Text('Your unsent changes will be lost.'),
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
    if (leave == true && mounted) {
      setState(() => dirty = false);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) Navigator.pop(context);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final role = ref.watch(accountControllerProvider).profile?.role;
    if (role != 'admin' && role != 'content_admin') {
      return const Scaffold(
        body: Center(child: Text('Administrator access required.')),
      );
    }
    return PopScope(
      canPop: !dirty && !saving,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) confirmLeave();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text('Edit ${widget.act.toUpperCase()} ${widget.section}'),
        ),
        body: loading
            ? const Center(child: CircularProgressIndicator())
            : Form(
                key: form,
                child: ListView(
                  padding: const EdgeInsets.all(20),
                  children: [
                    Text(
                      widget.language == 'te'
                          ? 'Telugu content'
                          : 'English content',
                    ),
                    if (error != null) ...[
                      Text(
                        error!,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                      if (!hasLoaded)
                        TextButton(
                          onPressed: load,
                          child: const Text('Retry loading'),
                        ),
                    ],
                    if (hasLoaded) ...[
                      TextFormField(
                        controller: heading,
                        enabled: !saving,
                        maxLength: 500,
                        decoration: const InputDecoration(
                          labelText: 'Section heading',
                        ),
                        validator: requiredText,
                        onChanged: (_) => setState(() => dirty = true),
                      ),
                      const Text(
                        'Add a template. Numbering, colour and indentation are automatic.',
                      ),
                      Wrap(
                        spacing: 8,
                        children: [
                          for (final kind in [
                            'heading',
                            'text',
                            'subsection',
                            'clause',
                            'subclause',
                          ])
                            ActionChip(
                              label: Text(kind),
                              onPressed: saving || blocks.length >= 200
                                  ? null
                                  : () => add(kind),
                            ),
                          ActionChip(
                            label: const Text('(1) > (a) > (i)'),
                            onPressed: saving || blocks.length > 197
                                ? null
                                : () {
                                    add('subsection');
                                    add('clause');
                                    add('subclause');
                                  },
                          ),
                        ],
                      ),
                      for (var i = 0; i < blocks.length; i++) blockCard(i),
                      TextFormField(
                        controller: reason,
                        enabled: !saving,
                        maxLength: 2000,
                        minLines: 2,
                        maxLines: 5,
                        decoration: const InputDecoration(
                          labelText: 'Why are you making this change?',
                        ),
                        validator: requiredText,
                        onChanged: (_) => setState(() => dirty = true),
                      ),
                      OutlinedButton(
                        onPressed: () => showDialog<void>(
                          context: context,
                          builder: (context) => AlertDialog(
                            title: const Text('Reader preview'),
                            content: SingleChildScrollView(
                              child: StatuteText(
                                title: heading.text,
                                text: '',
                                blocks: blocks
                                    .map(
                                      (b) => ProvisionBlock(
                                        b.kind,
                                        b.marker,
                                        b.text.text,
                                      ),
                                    )
                                    .toList(),
                                isDark:
                                    Theme.of(context).brightness ==
                                    Brightness.dark,
                                isTelugu: widget.language == 'te',
                              ),
                            ),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.pop(context),
                                child: const Text('Close'),
                              ),
                            ],
                          ),
                        ),
                        child: const Text('Preview'),
                      ),
                      FilledButton(
                        onPressed: saving ? null : submit,
                        child: Text(
                          saving ? 'Sending…' : 'Submit for approval',
                        ),
                      ),
                    ],
                  ],
                ),
              ),
      ),
    );
  }

  Widget blockCard(int i) {
    final block = blocks[i];
    return Card(
      key: ObjectKey(block),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(child: Text('${block.marker} ${block.kind}')),
                IconButton(
                  tooltip: 'Move up',
                  onPressed: saving || i == 0
                      ? null
                      : () => setState(() {
                          blocks.removeAt(i);
                          blocks.insert(i - 1, block);
                          renumber();
                        }),
                  icon: const Icon(Icons.arrow_upward),
                ),
                IconButton(
                  tooltip: 'Move down',
                  onPressed: saving || i == blocks.length - 1
                      ? null
                      : () => setState(() {
                          blocks.removeAt(i);
                          blocks.insert(i + 1, block);
                          renumber();
                        }),
                  icon: const Icon(Icons.arrow_downward),
                ),
                IconButton(
                  tooltip: 'Remove block',
                  onPressed: saving
                      ? null
                      : () => setState(() {
                          blocks.removeAt(i);
                          renumber();
                          WidgetsBinding.instance.addPostFrameCallback(
                            (_) => block.text.dispose(),
                          );
                        }),
                  icon: const Icon(Icons.delete_outline),
                ),
              ],
            ),
            TextFormField(
              controller: block.text,
              enabled: !saving,
              minLines: 2,
              maxLines: null,
              maxLength: 20000,
              decoration: InputDecoration(labelText: '${block.kind} content'),
              validator: requiredText,
              onChanged: (_) => setState(() => dirty = true),
            ),
          ],
        ),
      ),
    );
  }
}

String? requiredText(String? value) =>
    value == null || value.trim().isEmpty ? 'This field is required.' : null;
String adminError(Object error) {
  if (error is NotFoundException) {
    return 'Admin features are not available on this server yet. Please try again after the update.';
  }
  return error is ApiException
      ? error.message
      : 'Unable to complete this request. Please try again.';
}
