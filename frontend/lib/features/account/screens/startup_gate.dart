import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_motion.dart';
import '../controllers/account_controller.dart';
import '../providers/account_provider.dart';
import '../services/welcome_prefs.dart';
import '../../../shared/widgets/nyaya_logo.dart';
import 'welcome_screen.dart';

/// Decides what the app shows first.
///
/// - Registered session restored: the app, directly.
/// - Session refresh failed (expired): Welcome.
/// - Guest, and the user already passed Welcome (or a saved sign-in is only
///   unverified because the device is offline): the app.
/// - Otherwise (first launch, no session): Welcome.
///
/// The decision is made once, after the account controller has restored its
/// session (or after [maxWait]). Guest access never depends on the backend.
class StartupGate extends ConsumerStatefulWidget {
  const StartupGate({
    super.key,
    required this.accountController,
    required this.child,
    this.maxWait = const Duration(milliseconds: 2500),
    this.introDuration = Duration.zero,
  });

  final AccountController? accountController;
  final Widget child;
  final Duration maxWait;

  /// How long the launch animation plays on every cold start, before the
  /// Welcome screen or the app fades in. Zero skips it.
  final Duration introDuration;

  @visibleForTesting
  static bool shouldShowWelcome({
    required AccountAuthState state,
    required bool completed,
    required bool hasUnverifiedStoredSession,
  }) {
    if (state == AccountAuthState.registered) return false;
    if (state == AccountAuthState.sessionExpired) return true;
    return !(completed || hasUnverifiedStoredSession);
  }

  @override
  ConsumerState<StartupGate> createState() => _StartupGateState();
}

class _StartupGateState extends ConsumerState<StartupGate> {
  bool _prefsLoaded = false;
  bool _completed = false;
  bool _timedOut = false;
  bool? _showWelcome; // null while still deciding; latched once decided
  int _lastWelcomeGateRevision = 0;
  Timer? _timer;
  late final bool _sequenceEnabled = widget.introDuration > Duration.zero;
  bool _sequenceDone = false;
  bool _exitedToWelcomeAfterIntro = false;

  void _sequenceFinished() {
    if (mounted && !_sequenceDone) setState(() => _sequenceDone = true);
  }

  AccountController get _controller =>
      widget.accountController ?? ref.read(accountControllerProvider);

  @override
  void initState() {
    super.initState();
    final controller = _controller;
    _lastWelcomeGateRevision = controller.welcomeGateRevision;
    if (!controller.isInitialized) {
      unawaited(controller.initialize());
    }
    unawaited(_load());
    _timer = Timer(widget.maxWait, () {
      if (mounted) setState(() => _timedOut = true);
    });
  }

  Future<void> _load() async {
    final done = await WelcomePrefs.isCompleted();
    if (!mounted) return;
    setState(() {
      _completed = done;
      _prefsLoaded = true;
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _chooseGuest() {
    unawaited(WelcomePrefs.markCompleted());
    setState(() {
      _completed = true;
      _showWelcome = false;
    });
  }

  bool? _evaluate(AccountController c) {
    if (!_prefsLoaded) return null;
    if (c.welcomeGateRevision != _lastWelcomeGateRevision) {
      _lastWelcomeGateRevision = c.welcomeGateRevision;
      _completed = false;
      if (_sequenceDone) {
        _exitedToWelcomeAfterIntro = true;
      }
      return _showWelcome = true;
    }
    if (c.state == AccountAuthState.registered) {
      if (_showWelcome != false) unawaited(WelcomePrefs.markCompleted());
      return _showWelcome = false;
    }
    if (_showWelcome != null) return _showWelcome;
    if (!c.isInitialized && !_timedOut) return null;
    return _showWelcome = StartupGate.shouldShowWelcome(
      state: c.state,
      completed: _completed,
      hasUnverifiedStoredSession: c.hasUnverifiedStoredSession,
    );
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final welcome = _evaluate(controller);
        final Widget content;
        if (_sequenceEnabled &&
            (!_sequenceDone ||
                (welcome == true && !_exitedToWelcomeAfterIntro))) {
          content = LaunchSequence(
            key: const ValueKey('startup_intro'),
            accountController: controller,
            onGuest: _chooseGuest,
            welcomeNeeded: welcome,
            speed: widget.introDuration,
            onFinished: _sequenceFinished,
          );
        } else if (welcome == null) {
          content = const _Splash(key: ValueKey('startup_splash'));
        } else if (welcome) {
          content = WelcomeScreen(
            key: const ValueKey('startup_welcome'),
            accountController: controller,
            onGuest: _chooseGuest,
          );
        } else {
          content = KeyedSubtree(
            key: const ValueKey('startup_app'),
            child: widget.child,
          );
        }
        return AnimatedSwitcher(
          duration: AppMotion.reduced(context)
              ? Duration.zero
              : const Duration(milliseconds: 500),
          switchInCurve: Curves.easeOutCubic,
          switchOutCurve: Curves.easeIn,
          child: content,
        );
      },
    );
  }
}

class _Splash extends StatelessWidget {
  const _Splash({super.key});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      body: Center(
        child: Text(
          'NYAYA MITRA',
          style: TextStyle(
            fontFamily: 'Inter',
            fontSize: 22,
            fontWeight: FontWeight.w900,
            letterSpacing: 1,
            color: isDark ? AppColors.darkTextPrimary : AppColors.legalNavy,
          ),
        ),
      ),
    );
  }
}
