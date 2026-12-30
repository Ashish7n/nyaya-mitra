import 'package:flutter/material.dart';
import '../../core/network/api_exceptions.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../shared/widgets/editorial_card.dart';

/// Shared layout for administration, including narrow phones and wide editors.
class AdminScaffold extends StatelessWidget {
  const AdminScaffold({
    super.key,
    required this.appBar,
    required this.body,
    this.bottomNavigationBar,
    this.maxWidth = 900,
  });
  final PreferredSizeWidget appBar;
  final Widget body;
  final Widget? bottomNavigationBar;
  final double maxWidth;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: appBar,
    body: SafeArea(
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth),
          child: SizedBox(width: double.infinity, child: body),
        ),
      ),
    ),
    bottomNavigationBar: bottomNavigationBar,
  );
}

class AdminHeading extends StatelessWidget {
  const AdminHeading({super.key, required this.title, this.subtitle});
  final String title;
  final String? subtitle;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const AdminEyebrow('Administration'),
      const SizedBox(height: 8),
      Text(title, style: AppTypography.editorialTitle(context)),
      if (subtitle != null) ...[
        const SizedBox(height: 8),
        Text(
          subtitle!,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    ],
  );
}

class AdminEyebrow extends StatelessWidget {
  const AdminEyebrow(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Text(
    text.toUpperCase(),
    style: Theme.of(context).textTheme.labelMedium?.copyWith(
      letterSpacing: 1.1,
      color: adminGold(context),
    ),
  );
}

Color adminGold(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark
    ? AppColors.antiqueGoldLight
    : AppColors.champagneGoldText;

Color adminDanger(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark
    ? AppColors.reviewRemovedDark
    : AppColors.danger;

Color adminSuccess(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark
    ? AppColors.reviewAddedDark
    : AppColors.reviewAddedLight;

class AdminCard extends StatelessWidget {
  const AdminCard({
    super.key,
    required this.child,
    this.onTap,
    this.padding = const EdgeInsets.all(18),
  });
  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;
  @override
  Widget build(BuildContext context) => EditorialCard(
    borderRadius: 10,
    padding: padding,
    onTap: onTap,
    child: child,
  );
}

class AdminNotice extends StatelessWidget {
  const AdminNotice(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    decoration: BoxDecoration(
      color: Theme.of(context).brightness == Brightness.dark
          ? AppColors.champagneTintDark
          : AppColors.champagneTint,
      border: Border(left: BorderSide(color: adminGold(context), width: 3)),
      borderRadius: BorderRadius.circular(6),
    ),
    child: Text(text, style: Theme.of(context).textTheme.bodySmall),
  );
}

String partLabel(String kind) => switch (kind) {
  'heading' => 'Heading',
  'subsection' => 'Subsection',
  'clause' => 'Clause',
  'subclause' => 'Subclause',
  _ => 'Paragraph',
};

String requestStatusLabel(String status) => switch (status) {
  'pending' => 'Awaiting review',
  'published' => 'Approved',
  'rejected' => 'Changes requested',
  'superseded' => 'Earlier version',
  _ => status,
};

class RequestStatusBadge extends StatelessWidget {
  const RequestStatusBadge(this.status, {super.key});
  final String status;
  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final colour = switch (status) {
      'published' => adminSuccess(context),
      'rejected' => adminDanger(context),
      'pending' => dark ? const Color(0xFFE5C56B) : const Color(0xFF826018),
      _ => Theme.of(context).colorScheme.onSurfaceVariant,
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: colour.withValues(alpha: .10),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        requestStatusLabel(status),
        style: TextStyle(
          color: colour,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class AdminFooter extends StatelessWidget {
  const AdminFooter({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.surface,
      border: Border(top: BorderSide(color: Theme.of(context).dividerColor)),
    ),
    child: SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 860),
            child: SizedBox(width: double.infinity, child: child),
          ),
        ),
      ),
    ),
  );
}

class AdminMessage extends StatelessWidget {
  const AdminMessage({
    super.key,
    required this.title,
    required this.message,
    this.action,
  });
  final String title, message;
  final Widget? action;
  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: AdminCard(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.description_outlined,
              size: 36,
              color: adminGold(context),
            ),
            const SizedBox(height: 16),
            Text(
              title,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            Text(message, textAlign: TextAlign.center),
            if (action != null) ...[const SizedBox(height: 16), action!],
          ],
        ),
      ),
    ),
  );
}

String? requiredText(String? value) =>
    value == null || value.trim().isEmpty ? 'This field is required.' : null;
String adminError(Object error) {
  if (error is NotFoundException) {
    return 'This section or admin feature is unavailable. Please refresh and try again.';
  }
  return error is ApiException
      ? error.message
      : 'Unable to complete this request. Please try again.';
}
