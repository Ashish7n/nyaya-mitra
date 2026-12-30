import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../services/approved_content.dart';

/// Statutory text with hanging sub-section numbers. The wording is shown
/// exactly as stored; only the layout (indent and number column) is added.
class StatuteText extends StatelessWidget {
  const StatuteText({
    super.key,
    this.title,
    this.blocks,
    required this.text,
    required this.isDark,
    required this.isTelugu,
  });

  final String? title;
  final List<ProvisionBlock>? blocks;
  final String text;
  final bool isDark;
  final bool isTelugu;

  static final _clause = RegExp(
    r'^\s*\(([0-9]+[A-Za-z]?|[a-z]{1,4}|[A-Z])\)\s*(.*)$',
  );
  static final _lead = RegExp(
    r'^(.*?[\u2014\u2013]+)\s*\(([0-9]+[A-Za-z]?)\)\s*(.*)$',
  );
  static final _roman = RegExp(r'^(i|ii|iii|iv|v|vi|vii|viii|ix|x)$');

  int _level(String n) {
    if (RegExp(r'^[0-9]').hasMatch(n)) return 0;
    if (_roman.hasMatch(n)) return 2;
    return 1;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ink = isDark ? AppColors.darkTextPrimary : AppColors.legalNavy;
    final gold = isDark ? AppColors.antiqueGoldLight : AppColors.antiqueGold;
    final base =
        theme.textTheme.bodyLarge?.copyWith(
          fontSize: 17,
          height: isTelugu ? 1.9 : 1.75,
          color: ink,
        ) ??
        TextStyle(fontSize: 17, height: 1.75, color: ink);
    final numStyle = base.copyWith(fontWeight: FontWeight.w700, color: gold);

    Widget numberedBlock(String marker, String body, int level) {
      return Padding(
        padding: EdgeInsets.only(top: 10, left: level * 22.0),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(width: 34, child: Text(marker, style: numStyle)),
            Expanded(child: Text(body, style: base)),
          ],
        ),
      );
    }

    Widget clause(String n, String body) =>
        numberedBlock('($n)', body, _level(n));

    final children = <Widget>[];
    if (title != null) {
      children.add(
        Text(title!, style: base.copyWith(fontWeight: FontWeight.w700)),
      );
    }
    final structured = blocks;
    if (structured != null) {
      for (final block in structured) {
        // Older revisions sometimes include the printed title in the body.
        if (identical(block, structured.first) &&
            block.kind == 'text' &&
            block.text.trim() == title) {
          continue;
        }
        final level = switch (block.kind) {
          'clause' => 1,
          'subclause' => 2,
          _ => 0,
        };
        if (block.marker.isEmpty) {
          children.add(
            Padding(
              padding: EdgeInsets.only(
                top: 10,
                left: (block.parent ?? 0) * 22.0,
              ),
              child: Text(
                block.text,
                style: block.kind == 'heading'
                    ? base.copyWith(fontWeight: FontWeight.w700)
                    : base,
              ),
            ),
          );
        } else {
          children.add(numberedBlock(block.marker, block.text, level));
        }
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: children,
      );
    }
    for (final raw in text.split(RegExp(r'\r?\n'))) {
      final line = raw.trimRight();
      if (line.trim().isEmpty) {
        children.add(const SizedBox(height: 8));
        continue;
      }
      final lead = _lead.firstMatch(line);
      if (lead != null) {
        children.add(
          Text(
            lead.group(1)!,
            style: base.copyWith(fontWeight: FontWeight.w700),
          ),
        );
        children.add(clause(lead.group(2)!, lead.group(3)!));
        continue;
      }
      final c = _clause.firstMatch(line);
      if (c != null) {
        children.add(clause(c.group(1)!, c.group(2)!));
        continue;
      }
      final lower = line.trimLeft();
      final emphasised =
          lower.startsWith('Explanation') ||
          lower.startsWith('Illustration') ||
          lower.startsWith('Provided');
      children.add(
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Text(
            line,
            style: emphasised
                ? base.copyWith(fontWeight: FontWeight.w600)
                : base,
          ),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: children,
    );
  }
}

/// Fades and slides new provision content in whenever [triggerKey] changes.
class ContentEntrance extends StatefulWidget {
  const ContentEntrance({
    super.key,
    required this.triggerKey,
    required this.dx,
    required this.child,
  });

  final String triggerKey;
  final double dx;
  final Widget child;

  @override
  State<ContentEntrance> createState() => _ContentEntranceState();
}

class _ContentEntranceState extends State<ContentEntrance>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 300),
    value: 1,
  );

  @override
  void didUpdateWidget(ContentEntrance old) {
    super.didUpdateWidget(old);
    if (old.triggerKey != widget.triggerKey &&
        !(MediaQuery.maybeDisableAnimationsOf(context) ?? false)) {
      _c.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = CurvedAnimation(parent: _c, curve: Curves.easeOutCubic);
    return FadeTransition(
      opacity: t,
      child: SlideTransition(
        position: t.drive(
          Tween(
            begin: Offset(widget.dx, widget.dx == 0 ? 0.015 : 0),
            end: Offset.zero,
          ),
        ),
        child: widget.child,
      ),
    );
  }
}
