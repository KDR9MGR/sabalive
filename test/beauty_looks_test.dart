import 'package:flutter_test/flutter_test.dart';

import 'package:sabalive/services/beauty_looks.dart';

/// The five looks of the host's Beauty panel (owner, 2026-11-27: Natural, Glow, Rosy, Golden, Studio). The numbers were tuned on the owner's own photos with the
/// look-board script, so these checks hold the contract around them: the five exist in that order, a strength of 0 is the untouched picture, the strength scales
/// every value, and nothing can leave its range.
void main() {
  group('the five looks', () {
    test('Natural, Glow, Rosy, Golden, Studio, in that order, each with a stable id', () {
      expect([for (final l in kBeautyLooks) l.label], ['Natural', 'Glow', 'Rosy', 'Golden', 'Studio']);
      expect([for (final l in kBeautyLooks) l.id], ['natural', 'glow', 'rosy', 'golden', 'studio']);
    });

    test('beautyLookById finds each one and answers null for anything else', () {
      for (final l in kBeautyLooks) {
        expect(beautyLookById(l.id), same(l));
      }
      expect(beautyLookById(null), isNull);
      expect(beautyLookById(''), isNull);
      expect(beautyLookById('matte'), isNull);
    });

    test('every look changes the picture (a colour stage) and sets the four sliders', () {
      for (final l in kBeautyLooks) {
        expect(l.grade.isNone, isFalse, reason: l.id);
        expect(l.smooth + l.whiten + l.redness + l.sharpness, greaterThan(0), reason: l.id);
      }
    });

    test('every value stays where the shader and the phone accept it', () {
      for (final l in kBeautyLooks) {
        final g = l.grade;
        for (final v in [l.smooth, l.whiten, l.redness, l.sharpness, g.glow]) {
          expect(v, inInclusiveRange(0.0, 1.0), reason: l.id);
        }
        expect(g.exposure, inInclusiveRange(-0.5, 0.5), reason: l.id);
        expect(g.lift, inInclusiveRange(0.0, 0.3), reason: l.id);
        expect(g.contrast, inInclusiveRange(-0.5, 0.5), reason: l.id);
        expect(g.saturation, inInclusiveRange(-0.5, 0.5), reason: l.id);
        expect(g.warmth, inInclusiveRange(-0.2, 0.2), reason: l.id);
        expect(g.tint, inInclusiveRange(0.0, 0.3), reason: l.id);
        expect(g.fade, inInclusiveRange(0.0, 0.15), reason: l.id);
        expect(g.glowTint, hasLength(3));
        for (final c in g.glowTint) {
          expect(c, inInclusiveRange(0.0, 1.0), reason: l.id);
        }
      }
    });

    test('the tuned character of each look is still there (the numbers the owner approved)', () {
      final natural = beautyLookById('natural')!, glow = beautyLookById('glow')!, rosy = beautyLookById('rosy')!;
      final golden = beautyLookById('golden')!, studio = beautyLookById('studio')!;
      expect(natural.grade.glow, 0, reason: 'Natural is deliberately subtle: no bloom');
      expect(glow.grade.glow, greaterThan(rosy.grade.glow));
      expect(rosy.redness, greaterThan(0.5), reason: 'Rosy is the pink flush');
      expect(rosy.grade.tint, greaterThan(0));
      expect(golden.grade.warmth, greaterThan(0.05), reason: 'Golden is the warm one');
      expect(studio.grade.warmth, lessThan(0), reason: 'Studio is neutral to cool');
      expect(studio.sharpness, greaterThan(glow.sharpness), reason: 'Studio is the crisp one');
      expect(studio.grade.exposure, greaterThan(natural.grade.exposure), reason: 'Studio lifts a dim room');
    });
  });

  group('strength', () {
    test('0 is the untouched picture, 1 is the look as tuned', () {
      for (final l in kBeautyLooks) {
        expect(l.grade.scaled(0).isNone, isTrue, reason: l.id);
        final zero = l.levels(0);
        expect((zero.smooth, zero.whiten, zero.redness, zero.sharpness), (0.0, 0.0, 0.0, 0.0));
        final full = l.levels(1);
        expect((full.smooth, full.whiten, full.redness, full.sharpness), (l.smooth, l.whiten, l.redness, l.sharpness));
        expect(l.grade.scaled(1).exposure, l.grade.exposure);
      }
    });

    test('it scales every value, and not the colour of the bloom', () {
      final g = beautyLookById('glow')!.grade.scaled(0.5);
      expect(g.exposure, closeTo(0.035, 1e-12));
      expect(g.lift, closeTo(0.03, 1e-12));
      expect(g.contrast, closeTo(-0.025, 1e-12));
      expect(g.saturation, closeTo(0.025, 1e-12));
      expect(g.warmth, closeTo(0.0125, 1e-12));
      expect(g.glow, closeTo(0.35, 1e-12));
      expect(g.fade, closeTo(0.015, 1e-12));
      expect(g.glowTint, [1.0, 0.93, 0.85]);
    });

    test('a strength outside 0..1 (or not a number) is held inside it', () {
      final look = beautyLookById('studio')!;
      expect(look.grade.scaled(3).exposure, look.grade.exposure);
      expect(look.grade.scaled(-1).isNone, isTrue);
      expect(look.grade.scaled(double.nan).isNone, isTrue);
      expect(look.levels(double.nan).smooth, 0.0);
      expect(look.levels(5).sharpness, look.sharpness);
    });

    test('the strength travels with the values (the shader fades its highlight shoulder in with it)', () {
      final look = beautyLookById('studio')!;
      expect(look.grade.scaled(0.25).amount, 0.25);
      expect(look.grade.scaled(1).amount, 1.0);
      expect(look.grade.scaled(0).amount, 0.0);
      expect(look.grade.scaled(9).amount, 1.0);
      expect(look.grade.scaled(double.nan).amount, 0.0);
      expect(look.grade.amount, 0.0, reason: 'a look at rest is not scaled by anything');
    });

    test('a budget phone leaves out the bloom only', () {
      final g = beautyLookById('glow')!.grade.scaled(1, withGlow: false);
      expect(g.glow, 0);
      expect(g.exposure, 0.07);
      expect(g.isNone, isFalse);
    });

    test('the sliders a look sets at the default strength are a clearly visible but gentle step', () {
      for (final l in kBeautyLooks) {
        final s = l.levels(kDefaultLookStrength);
        expect(s.smooth, lessThanOrEqualTo(0.5), reason: l.id);
        expect(s.whiten, lessThanOrEqualTo(0.5), reason: l.id);
        expect(s.redness, lessThanOrEqualTo(0.5), reason: l.id);
      }
      expect(kDefaultLookStrength, 0.6);
    });
  });

  group('the map sent to the phone', () {
    test('has exactly the keys the Kotlin side reads', () {
      expect(
        BeautyGrade.none.toMap().keys,
        unorderedEquals(['exposure', 'lift', 'contrast', 'saturation', 'warmth', 'tint', 'glow', 'fade', 'glowR', 'glowG', 'glowB', 'amount']),
      );
    });

    test('carries the values and the bloom colour', () {
      final m = beautyLookById('golden')!.grade.toMap();
      expect(m['warmth'], 0.085);
      expect(m['glow'], 0.12);
      expect([m['glowR'], m['glowG'], m['glowB']], [1.0, 0.85, 0.60]);
    });

    test('no stage at all is every number 0 with a white bloom', () {
      final m = BeautyGrade.none.toMap();
      for (final k in ['exposure', 'lift', 'contrast', 'saturation', 'warmth', 'tint', 'glow', 'fade']) {
        expect(m[k], 0.0, reason: k);
      }
      expect([m['glowR'], m['glowG'], m['glowB']], [1.0, 1.0, 1.0]);
      expect(m['amount'], 0.0);
      expect(BeautyGrade.none.isNone, isTrue);
    });
  });
}
