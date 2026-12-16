import 'package:flutter_test/flutter_test.dart';
import 'package:nyaya_mitra/features/sections/navigation/section_nav.dart';

void main() {
  test('same chapter: both normal', () {
    final t = computeNavTones(
      hasPrevious: true,
      hasNext: true,
      previousCrosses: false,
      nextCrosses: false,
    );
    expect(t.previous, NavTone.normal);
    expect(t.next, NavTone.normal);
  });
  test('next crosses: only next is dark', () {
    final t = computeNavTones(
      hasPrevious: true,
      hasNext: true,
      previousCrosses: false,
      nextCrosses: true,
    );
    expect(t.previous, NavTone.normal);
    expect(t.next, NavTone.dark);
  });
  test('first and last are disabled', () {
    expect(
      computeNavTones(
        hasPrevious: false,
        hasNext: true,
        previousCrosses: false,
        nextCrosses: false,
      ).previous,
      NavTone.disabled,
    );
    expect(
      computeNavTones(
        hasPrevious: true,
        hasNext: false,
        previousCrosses: false,
        nextCrosses: false,
      ).next,
      NavTone.disabled,
    );
  });
}
