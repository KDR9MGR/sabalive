import 'package:flutter_test/flutter_test.dart';

import 'package:sabalive/services/auto_natural_look.dart';
import 'package:sabalive/services/beauty_looks.dart';

/// The automatic Natural look (owner, 2026-11-27): an AR filter brings it, it never fights the host.
void main() {
  AutoLookStep pick(
    AutoNaturalLook a, {
    String? from,
    String? to,
    bool beautyOn = false,
    BeautyLook? look,
  }) => a.onArFilterChanged(
    previous: from,
    next: to,
    beautyOn: beautyOn,
    chosenLook: look,
  );

  test('it is the Natural look at a gentle strength', () {
    expect(AutoNaturalLook.look.id, 'natural');
    expect(AutoNaturalLook.strength, lessThan(kDefaultLookStrength));
    expect(AutoNaturalLook.strength, greaterThan(0.2));
  });

  test(
    'picking a filter with Beauty untouched applies it, and clearing the filter takes it off again',
    () {
      final a = AutoNaturalLook();
      expect(pick(a, to: 'halo'), AutoLookStep.apply);
      expect(a.isAutoOn, isTrue);
      expect(
        pick(
          a,
          from: 'halo',
          to: null,
          beautyOn: true,
          look: AutoNaturalLook.look,
        ),
        AutoLookStep.revert,
      );
      expect(a.isAutoOn, isFalse);
    },
  );

  test('switching from one filter to another keeps the look as it is', () {
    final a = AutoNaturalLook();
    expect(pick(a, to: 'halo'), AutoLookStep.apply);
    expect(
      pick(
        a,
        from: 'halo',
        to: 'crown_3d',
        beautyOn: true,
        look: AutoNaturalLook.look,
      ),
      AutoLookStep.none,
    );
    expect(a.isAutoOn, isTrue);
    expect(
      pick(
        a,
        from: 'crown_3d',
        to: null,
        beautyOn: true,
        look: AutoNaturalLook.look,
      ),
      AutoLookStep.revert,
    );
  });

  test(
    'it does nothing when Beauty is already on or a look is already chosen',
    () {
      expect(
        pick(AutoNaturalLook(), to: 'halo', beautyOn: true),
        AutoLookStep.none,
      );
      expect(
        pick(AutoNaturalLook(), to: 'halo', look: beautyLookById('rosy')),
        AutoLookStep.none,
      );
      final a = AutoNaturalLook();
      expect(pick(a, to: 'halo', beautyOn: true), AutoLookStep.none);
      expect(
        pick(a, from: 'halo', to: null, beautyOn: true),
        AutoLookStep.none,
        reason: 'it put nothing on, so it takes nothing off',
      );
    },
  );

  test(
    'once the host has used a Beauty control it stays out of the way for the rest of the live',
    () {
      final a = AutoNaturalLook();
      a.hostTouchedBeauty();
      expect(pick(a, to: 'halo'), AutoLookStep.none);
      expect(a.isAutoOn, isFalse);
    },
  );

  test(
    'if the host changes Beauty while the automatic look is on, the look becomes theirs and stays when the filter goes off',
    () {
      final a = AutoNaturalLook();
      expect(pick(a, to: 'halo'), AutoLookStep.apply);
      a.hostTouchedBeauty();
      expect(a.isAutoOn, isFalse);
      expect(
        pick(
          a,
          from: 'halo',
          to: null,
          beautyOn: true,
          look: AutoNaturalLook.look,
        ),
        AutoLookStep.none,
      );
      // and a later filter does not bring it back by itself
      expect(pick(a, to: 'crown_3d', beautyOn: true), AutoLookStep.none);
    },
  );

  test(
    'after it was taken off, picking a filter again applies it again (the host never touched Beauty)',
    () {
      final a = AutoNaturalLook();
      expect(pick(a, to: 'halo'), AutoLookStep.apply);
      expect(
        pick(
          a,
          from: 'halo',
          to: null,
          beautyOn: true,
          look: AutoNaturalLook.look,
        ),
        AutoLookStep.revert,
      );
      expect(pick(a, to: 'butterfly_3d'), AutoLookStep.apply);
    },
  );

  test('nothing happens when no filter changes', () {
    final a = AutoNaturalLook();
    expect(pick(a, from: null, to: null), AutoLookStep.none);
    expect(
      pick(a, from: 'halo', to: 'halo', beautyOn: true),
      AutoLookStep.none,
    );
  });
}
