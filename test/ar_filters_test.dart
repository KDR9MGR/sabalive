import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:sabalive/services/ar_filters.dart';

/// The 12 AR face filters (owner, 2026-11-27: "3 for each category"). The Kotlin side (ArEffects.kt) draws them by id, so the ids are pinned against its source.
void main() {
  test('twelve filters, three in each of the four categories', () {
    expect(kArFilters, hasLength(12));
    expect(ArCategory.values, hasLength(4));
    for (final c in ArCategory.values) {
      expect(arFiltersIn(c), hasLength(3), reason: c.name);
    }
    expect({for (final f in kArFilters) f.id}, hasLength(12), reason: 'ids are unique');
    for (final f in kArFilters) {
      expect(f.label, isNotEmpty);
      expect(f.emoji, isNotEmpty);
    }
  });

  test('the categories and filters are the ones the owner approved, in order', () {
    expect([for (final c in ArCategory.values) c.label], ['Face Effects', 'Face Accessories', '3D Face Filters', 'Head Tracking']);
    expect([for (final f in arFiltersIn(ArCategory.faceEffects)) f.label], ['Heart eyes', 'Kiss hearts', 'Sparkle cheeks']);
    expect([for (final f in arFiltersIn(ArCategory.faceAccessories)) f.label], ['Heart sunglasses', 'Flower crown', 'Pearl headband']);
    expect([for (final f in arFiltersIn(ArCategory.face3d)) f.label], ['3D golden crown', '3D butterfly', '3D rose-gold glasses']);
    expect([for (final f in arFiltersIn(ArCategory.headTracking)) f.label], ['Halo', 'Orbiting hearts', 'Drifting petals']);
  });

  test('the ids are exactly the ones the Kotlin effects answer to, in the same order', () {
    final source = File('android/app/src/main/kotlin/com/sabalive/in/ar/ArEffects.kt').readAsStringSync();
    final list = RegExp(r'val ids: List<String> = listOf\(([^)]*)\)', dotAll: true).firstMatch(source)!.group(1)!;
    final kotlinIds = RegExp(r'"([a-z0-9_]+)"').allMatches(list).map((m) => m.group(1)!).toList();
    expect([for (final f in kArFilters) f.id], kotlinIds);
    // and every one has a `create` branch
    for (final id in kotlinIds) {
      expect(source, contains('"$id" ->'), reason: id);
    }
  });

  test('filters that react to the face say what to do', () {
    expect(arFilterById('heart_eyes')!.hint, contains('Smile'));
    expect(arFilterById('kiss_hearts')!.hint, contains('kiss'));
    expect(arFilterById('halo')!.hint, isNull);
  });

  test('arFilterById finds each filter and answers null for anything else', () {
    for (final f in kArFilters) {
      expect(arFilterById(f.id), same(f));
    }
    expect(arFilterById(null), isNull);
    expect(arFilterById(''), isNull);
    expect(arFilterById('unicorn'), isNull);
  });

  test('the phone\'s status words become states, and anything odd is off', () {
    expect(arStateOf('loading'), ArState.loading);
    expect(arStateOf('searching'), ArState.searching);
    expect(arStateOf('tracking'), ArState.tracking);
    expect(arStateOf('off'), ArState.off);
    expect(arStateOf('failed: the face model did not load'), ArState.failed);
    expect(arStateOf('failed'), ArState.failed);
    expect(arStateOf(null), ArState.off);
    expect(arStateOf('wat'), ArState.off);
  });
}
