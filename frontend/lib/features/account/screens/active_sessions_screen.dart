import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../controllers/account_controller.dart';
import '../models/account_models.dart';

/// Displays active server sessions for the signed-in account and lets the user
/// revoke individual sessions or sign out from all devices.
class ActiveSessionsScreen extends StatefulWidget {
  final AccountController accountController;

  const ActiveSessionsScreen({super.key, required this.accountController});

  @override
  State<ActiveSessionsScreen> createState() => _ActiveSessionsScreenState();
}

class _ActiveSessionsScreenState extends State<ActiveSessionsScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && widget.accountController.isRegistered) {
        widget.accountController.loadActiveSessions();
      }
    });
  }

  String _formatDateTime(DateTime dt) {
    final local = dt.toLocal();
    final y = local.year.toString().padLeft(4, '0');
    final m = local.month.toString().padLeft(2, '0');
    final d = local.day.toString().padLeft(2, '0');
    final hh = local.hour.toString().padLeft(2, '0');
    final mm = local.minute.toString().padLeft(2, '0');
    return '$y-$m-$d $hh:$mm';
  }

  Future<void> _confirmRevokeSession(ActiveUserSession session) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          session.isCurrent ? 'Sign Out Current Session?' : 'Revoke Session?',
        ),
        content: Text(
          session.isCurrent
              ? 'This will sign out the current device. Your local bookmarks and reading history will remain on this device.'
              : 'That device will be signed out and required to sign in again.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(session.isCurrent ? 'Sign Out' : 'Revoke'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    final ok = await widget.accountController.revokeSession(session.sessionId);
    if (!mounted) return;

    if (session.isCurrent && !widget.accountController.isRegistered) {
      Navigator.of(context).pop();
      return;
    }

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? 'Session revoked.'
              : (widget.accountController.errorMessage ??
                    'Failed to revoke session.'),
        ),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _confirmLogoutAll() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Sign Out All Devices?'),
        content: const Text(
          'This revokes all active Nyaya Mitra sessions across every signed-in device. Local bookmarks and reading history on this device remain untouched.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.statusError,
            ),
            child: const Text('Log Out All Devices'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    final ok = await widget.accountController.logoutAllDevices();
    if (!mounted) return;
    if (ok) {
      Navigator.of(context).pop();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            widget.accountController.errorMessage ??
                'Unable to revoke all sessions.',
          ),
          backgroundColor: AppColors.statusError,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final ink = isDark ? AppColors.darkTextPrimary : AppColors.legalNavy;
    final sub = isDark
        ? AppColors.darkTextSecondary
        : AppColors.lightTextSecondary;
    final surface = isDark ? AppColors.darkSurface : AppColors.lightSurface;
    final border = isDark ? AppColors.darkBorder : AppColors.lightBorder;
    final gold = isDark ? AppColors.antiqueGoldLight : AppColors.antiqueGold;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Active Sessions'),
        foregroundColor: ink,
        iconTheme: IconThemeData(color: ink),
        actions: [
          IconButton(
            key: const Key('sessions_refresh_button'),
            tooltip: 'Refresh sessions',
            icon: const Icon(Icons.refresh),
            onPressed: widget.accountController.isBusy
                ? null
                : widget.accountController.loadActiveSessions,
          ),
        ],
      ),
      body: ListenableBuilder(
        listenable: widget.accountController,
        builder: (context, _) {
          final sessions = widget.accountController.sessions;
          final isBusy = widget.accountController.isBusy;

          if (!widget.accountController.isRegistered) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  widget.accountController.errorMessage ??
                      widget.accountController.statusNotice ??
                      'No active registered session.',
                  style: theme.textTheme.bodyMedium?.copyWith(color: sub),
                  textAlign: TextAlign.center,
                ),
              ),
            );
          }

          return Column(
            children: [
              if (widget.accountController.errorMessage != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                  child: Text(
                    widget.accountController.errorMessage!,
                    style: const TextStyle(color: AppColors.statusError),
                  ),
                ),
              Expanded(
                child: isBusy && sessions.isEmpty
                    ? const Center(child: CircularProgressIndicator())
                    : sessions.isEmpty
                    ? Center(
                        child: Text(
                          'No active sessions found.',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: sub,
                          ),
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
                        itemCount: sessions.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 12),
                        itemBuilder: (context, index) {
                          final session = sessions[index];
                          return Container(
                            key: Key('session_item_${session.sessionId}'),
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: surface,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: session.isCurrent ? gold : border,
                              ),
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Icon(
                                  Icons.devices_outlined,
                                  color: session.isCurrent ? gold : sub,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              (session.deviceInfo
                                                          ?.trim()
                                                          .isNotEmpty ==
                                                      true)
                                                  ? session.deviceInfo!
                                                  : 'Nyaya Mitra Device',
                                              style: TextStyle(
                                                fontSize: 15,
                                                fontWeight: FontWeight.w700,
                                                color: ink,
                                              ),
                                            ),
                                          ),
                                          if (session.isCurrent)
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 8,
                                                    vertical: 3,
                                                  ),
                                              decoration: BoxDecoration(
                                                color: gold.withValues(
                                                  alpha: 0.18,
                                                ),
                                                borderRadius:
                                                    BorderRadius.circular(6),
                                              ),
                                              child: Text(
                                                'This device',
                                                style: TextStyle(
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.w700,
                                                  color: gold,
                                                ),
                                              ),
                                            ),
                                        ],
                                      ),
                                      const SizedBox(height: 6),
                                      Text(
                                        'Last used: ${_formatDateTime(session.lastUsedAt)}\nExpires: ${_formatDateTime(session.expiresAt)}',
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(
                                              color: sub,
                                              height: 1.45,
                                            ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                TextButton(
                                  key: Key(
                                    'revoke_session_${session.sessionId}',
                                  ),
                                  onPressed: isBusy
                                      ? null
                                      : () => _confirmRevokeSession(session),
                                  child: Text(
                                    session.isCurrent ? 'Sign out' : 'Revoke',
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                child: OutlinedButton.icon(
                  key: const Key('sessions_logout_all_button'),
                  onPressed: isBusy ? null : _confirmLogoutAll,
                  icon: const Icon(Icons.logout, color: AppColors.statusError),
                  label: const Text(
                    'Log Out All Devices',
                    style: TextStyle(color: AppColors.statusError),
                  ),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(48),
                    side: BorderSide(
                      color: AppColors.statusError.withValues(alpha: 0.5),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
