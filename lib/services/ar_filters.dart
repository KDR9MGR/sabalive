/// The AR face filters of the host's Beauty panel (owner, 2026-11-27: "3 for each category"): hearts, flowers, crowns, a halo and more, drawn on the host's face
/// inside the video itself by the phone (android/app/src/main/kotlin/com/sabalive/in/ar), so every viewer sees them. MS cloud lives, Android only.
///
/// The ids are the ones `ArEffects` (Kotlin) knows: keep the two lists in step (test/ar_filters_test.dart pins them).
library;

enum ArCategory {
  faceEffects('Face Effects'),
  faceAccessories('Face Accessories'),
  face3d('3D Face Filters'),
  headTracking('Head Tracking');

  const ArCategory(this.label);

  /// The title of the row in the picker.
  final String label;
}

class ArFilter {
  const ArFilter({
    required this.id,
    required this.category,
    required this.label,
    required this.emoji,
    this.hint,
  });

  /// Stable key shared with the Kotlin side.
  final String id;
  final ArCategory category;

  /// The name under the chip.
  final String label;

  /// A picture for the chip (an emoji: nothing to bundle).
  final String emoji;

  /// What to do to see it work, for filters that react to the face.
  final String? hint;
}

const kArFilters = <ArFilter>[
  // react to the expression
  ArFilter(
    id: 'heart_eyes',
    category: ArCategory.faceEffects,
    label: 'Heart eyes',
    emoji: '😍',
    hint: 'Smile to make hearts',
  ),
  ArFilter(
    id: 'kiss_hearts',
    category: ArCategory.faceEffects,
    label: 'Kiss hearts',
    emoji: '😘',
    hint: 'Blow a kiss to the camera',
  ),
  ArFilter(
    id: 'sparkle_cheeks',
    category: ArCategory.faceEffects,
    label: 'Sparkle cheeks',
    emoji: '✨',
    hint: 'Laugh for a burst of sparkles',
  ),
  // flat things stuck to the face
  ArFilter(
    id: 'heart_sunglasses',
    category: ArCategory.faceAccessories,
    label: 'Heart sunglasses',
    emoji: '🕶️',
  ),
  ArFilter(
    id: 'flower_crown',
    category: ArCategory.faceAccessories,
    label: 'Flower crown',
    emoji: '🌸',
  ),
  ArFilter(
    id: 'pearl_headband',
    category: ArCategory.faceAccessories,
    label: 'Pearl headband',
    emoji: '🤍',
  ),
  // shaded 3D models that turn with the head
  ArFilter(
    id: 'crown_3d',
    category: ArCategory.face3d,
    label: '3D golden crown',
    emoji: '👑',
  ),
  ArFilter(
    id: 'butterfly_3d',
    category: ArCategory.face3d,
    label: '3D butterfly',
    emoji: '🦋',
  ),
  ArFilter(
    id: 'glasses_3d',
    category: ArCategory.face3d,
    label: '3D rose-gold glasses',
    emoji: '👓',
  ),
  // float around the head and follow it
  ArFilter(
    id: 'halo',
    category: ArCategory.headTracking,
    label: 'Halo',
    emoji: '😇',
  ),
  ArFilter(
    id: 'orbiting_hearts',
    category: ArCategory.headTracking,
    label: 'Orbiting hearts',
    emoji: '💞',
  ),
  ArFilter(
    id: 'drifting_petals',
    category: ArCategory.headTracking,
    label: 'Drifting petals',
    emoji: '🌺',
  ),
];

/// The filter with this [id], or null.
ArFilter? arFilterById(String? id) {
  if (id == null) return null;
  for (final f in kArFilters) {
    if (f.id == id) return f;
  }
  return null;
}

/// The filters of one category, in the picker's order.
List<ArFilter> arFiltersIn(ArCategory category) => [
  for (final f in kArFilters)
    if (f.category == category) f,
];

/// What the phone says about the AR filters (the answer of `arStatus`).
enum ArState { off, loading, searching, tracking, failed }

ArState arStateOf(String? raw) {
  if (raw == null) return ArState.off;
  if (raw.startsWith('failed')) return ArState.failed;
  switch (raw) {
    case 'loading':
      return ArState.loading;
    case 'searching':
      return ArState.searching;
    case 'tracking':
      return ArState.tracking;
    default:
      return ArState.off;
  }
}
