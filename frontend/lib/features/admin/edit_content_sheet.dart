import 'package:flutter/material.dart';
import 'admin_widgets.dart';

Future<String?> chooseContentTemplate(
  BuildContext context, {
  required bool allowGroup,
}) => showModalBottomSheet<String>(
  context: context,
  showDragHandle: true,
  isScrollControlled: true,
  useSafeArea: true,
  builder: (context) => SafeArea(
    child: ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      children: [
        const AdminEyebrow('Content structure'),
        const SizedBox(height: 8),
        Text('Add content', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 8),
        const Text('Choose the structure. Numbering follows automatically.'),
        const SizedBox(height: 16),
        if (allowGroup)
          ListTile(
            title: const Text('Numbered group'),
            subtitle: const Text(
              '(1) Subsection    (a) Clause    (i) Subclause',
            ),
            onTap: () => Navigator.pop(context, 'group'),
          ),
        for (final item in [
          ('heading', 'H'),
          ('text', '¶'),
          ('subsection', '(1)'),
          ('clause', '(a)'),
          ('subclause', '(i)'),
        ])
          ListTile(
            leading: SizedBox(
              width: 36,
              child: Text(
                item.$2,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.secondary,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            title: Text(partLabel(item.$1)),
            onTap: () => Navigator.pop(context, item.$1),
          ),
      ],
    ),
  ),
);

class InlineContentField extends StatefulWidget {
  const InlineContentField({
    super.key,
    required this.initial,
    required this.kind,
    required this.onChanged,
    required this.onFormat,
  });
  final String initial, kind;
  final ValueChanged<String> onChanged;
  final void Function(TextSelection, String) onFormat;
  @override
  State<InlineContentField> createState() => _InlineState();
}

class _InlineState extends State<InlineContentField> {
  late final controller = TextEditingController(text: widget.initial);
  final focus = FocusNode();
  @override
  void dispose() {
    controller.dispose();
    focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tagStyle = theme.textTheme.labelMedium?.copyWith(
      fontFamily: 'Inter',
      fontWeight: FontWeight.w600,
      color: adminGold(context),
    );
    final kind = widget.kind;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextFieldTapRegion(
          child: InkWell(
            onTap: () => choose(const TextSelection.collapsed(offset: 0)),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(child: Text('<$kind>', style: tagStyle)),
                  const Icon(Icons.expand_more, size: 16),
                ],
              ),
            ),
          ),
        ),
        TextFormField(
          controller: controller,
          focusNode: focus,
          maxLines: null,
          maxLength: 20000,
          style: theme.textTheme.bodyLarge?.copyWith(
            height: 1.6,
            fontWeight: widget.kind == 'heading'
                ? FontWeight.bold
                : FontWeight.normal,
          ),
          decoration: InputDecoration(
            hintText: partLabel(widget.kind),
            border: InputBorder.none,
            enabledBorder: InputBorder.none,
            focusedBorder: InputBorder.none,
            filled: false,
            counterText: '',
            contentPadding: const EdgeInsets.symmetric(vertical: 10),
          ),
          onChanged: widget.onChanged,
          contextMenuBuilder: (context, state) =>
              AdaptiveTextSelectionToolbar.buttonItems(
                anchors: state.contextMenuAnchors,
                buttonItems: [
                  if (!controller.selection.isCollapsed)
                    ContextMenuButtonItem(
                      label: 'Format',
                      onPressed: () {
                        state.hideToolbar();
                        choose(controller.selection);
                      },
                    ),
                  ...state.contextMenuButtonItems,
                ],
              ),
        ),
        ListenableBuilder(
          listenable: Listenable.merge([focus, controller]),
          builder: (context, _) {
            if (!focus.hasFocus) return const SizedBox.shrink();
            final range = controller.selection;
            return TextFieldTapRegion(
              child: TextButton.icon(
                icon: const Icon(Icons.format_list_numbered, size: 18),
                label: Text(
                  range.isCollapsed ? 'Format paragraph' : 'Format selection',
                ),
                onPressed: () => choose(range),
              ),
            );
          },
        ),
      ],
    );
  }

  Future<void> choose(TextSelection range) async {
    final kind = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.symmetric(horizontal: 20),
          children: [
            Text(
              range.isCollapsed ? 'Format paragraph' : 'Format selection',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            for (final option in [
              ('heading', 'H', 'Heading'),
              ('text', '¶', 'Text'),
              ('subsection', '(1)', 'Subsection'),
              ('clause', '(a)', 'Clause'),
              ('subclause', '(i)', 'Subclause'),
            ])
              ListTile(
                leading: Text(option.$2),
                title: Text(option.$3),
                subtitle:
                    option.$1 == 'text' &&
                        (widget.kind == 'clause' || widget.kind == 'subclause')
                    ? const Text(
                        'Move outside the clause, under the current subsection',
                      )
                    : null,
                onTap: () => Navigator.pop(context, option.$1),
              ),
          ],
        ),
      ),
    );
    if (mounted && kind != null) widget.onFormat(range, kind);
  }
}
