import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Provider supplying the [SharedPreferences] instance for reading-scale
/// persistence so existing double values stored under `'reading_text_size'`
/// remain readable and tests can override storage deterministically.
final sharedPreferencesProvider =
    Provider<Future<SharedPreferences> Function()>(
      (ref) => SharedPreferences.getInstance,
    );

/// Riverpod 3 notifier managing the statutory reading text scale factor.
class ReadingScaleNotifier extends Notifier<double> {
  static const String storageKey = 'reading_text_size';
  static const double defaultScale = 1.0;
  static const double minScale = 0.9;
  static const double maxScale = 1.15;
  static const Map<String, double> levels = {
    'Small': minScale,
    'Medium': defaultScale,
    'Large': maxScale,
  };
  static const List<double> _orderedSteps = [minScale, defaultScale, maxScale];

  bool _isInitialized = false;
  bool _userExplicitlyModified = false;
  String? _errorMessage;

  bool get isInitialized => _isInitialized;
  String? get errorMessage => _errorMessage;

  @override
  double build() => defaultScale;

  /// Restores the saved reading scale asynchronously without overwriting
  /// an explicit selection made before restoration completes.
  Future<void> initialize() async {
    if (_isInitialized) return;

    try {
      final prefs = await ref.read(sharedPreferencesProvider)();
      if (!ref.mounted) return;
      final stored = prefs.getDouble(storageKey);
      if (!_userExplicitlyModified && stored != null) {
        final validated = validateScale(stored);
        if (validated != null && state != validated) {
          state = validated;
        }
      }
      _errorMessage = null;
    } catch (e) {
      _errorMessage = 'Failed to load reading scale: $e';
    } finally {
      _isInitialized = true;
    }
  }

  /// Sets and persists the reading scale, rejecting NaN/infinity and clamping
  /// valid values to `[minScale, maxScale]`. Avoids redundant writes.
  Future<void> setScale(double value) async {
    final validated = validateScale(value);
    if (validated == null) return;

    _userExplicitlyModified = true;
    if (state == validated) return;

    state = validated;

    try {
      final prefs = await ref.read(sharedPreferencesProvider)();
      await prefs.setDouble(storageKey, validated);
      _errorMessage = null;
    } catch (e) {
      _errorMessage = 'Failed to persist reading scale: $e';
    }
  }

  /// Steps up to the next discrete reading scale level, capped at [maxScale].
  Future<void> increase() async {
    final next = _orderedSteps.firstWhere(
      (step) => step > state + 1e-9,
      orElse: () => maxScale,
    );
    await setScale(next);
  }

  /// Steps down to the previous discrete reading scale level, floored at [minScale].
  Future<void> decrease() async {
    final prev = _orderedSteps.lastWhere(
      (step) => step < state - 1e-9,
      orElse: () => minScale,
    );
    await setScale(prev);
  }

  /// Returns a clamped finite scale in `[minScale, maxScale]`, or `null` if
  /// [value] is NaN or infinite.
  static double? validateScale(double value) {
    if (!value.isFinite) return null;
    return value.clamp(minScale, maxScale).toDouble();
  }
}

/// Global provider for the statutory reading text scale factor.
final readingScaleProvider = NotifierProvider<ReadingScaleNotifier, double>(
  ReadingScaleNotifier.new,
);
