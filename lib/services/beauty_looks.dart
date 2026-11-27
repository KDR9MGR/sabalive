/// The "looks" of the host's Beauty panel (owner, 2026-11-27: "approve all five": Natural, Glow, Rosy, Golden, Studio).
///
/// A look is a preset of the four existing sliders (smooth / whiten / redness / sharpen) PLUS a colour stage that the phone's GPU filter applies after them
/// (android/app/src/main/kotlin/com/sabalive/in/beauty/BeautyVideoProcessor.kt). One STRENGTH (0..1) scales every value of a look: strength 0 is the untouched picture.
///
/// The numbers are the ones tuned on the owner's two sample photos with the look-board script (HANDOFF.md, 2026-11-27); they are plain data on purpose, so a later
/// panel-managed look can arrive as the same shape. MS cloud lives only (Agora's own filter has no colour stage), Android only.
library;

/// The colour stage of a look, each value at strength 1. The phone's shader multiplies them by the strength before it uses them (this class does it in [scaled]).
class BeautyGrade {
  const BeautyGrade({
    this.exposure = 0,
    this.lift = 0,
    this.contrast = 0,
    this.saturation = 0,
    this.warmth = 0,
    this.tint = 0,
    this.glow = 0,
    this.fade = 0,
    this.glowTint = const [1.0, 1.0, 1.0],
    this.amount = 0,
  });

  /// Brightness gain (a soft shoulder keeps bright walls from burning to pure white).
  final double exposure;

  /// Lifts the shadows.
  final double lift;

  /// Contrast around mid-grey (negative = flatter).
  final double contrast;

  /// Colour strength around the grey of each pixel (negative = paler).
  final double saturation;

  /// Warm (positive) or cool (negative).
  final double warmth;

  /// A pink flush, weighted towards skin.
  final double tint;

  /// A soft bloom of the bright parts (the radiant-skin look).
  final double glow;

  /// Milky black point.
  final double fade;

  /// The colour of the bloom (red, green, blue, each 0..1).
  final List<double> glowTint;

  /// The strength these values were scaled by (0..1). The shader fades its highlight shoulder in with it, so the first notch of the slider never drops a white wall to grey.
  final double amount;

  static const none = BeautyGrade();

  /// True when nothing in the stage would change a picture.
  bool get isNone =>
      exposure == 0 && lift == 0 && contrast == 0 && saturation == 0 && warmth == 0 && tint == 0 && glow == 0 && fade == 0;

  /// Every value times [s] (held inside 0..1, a NaN is 0). [withGlow] false drops the bloom: it is the dearest part of the shader, so a budget phone skips it.
  BeautyGrade scaled(double s, {bool withGlow = true}) {
    final k = s.isNaN ? 0.0 : s.clamp(0.0, 1.0).toDouble();
    return BeautyGrade(
      exposure: exposure * k,
      lift: lift * k,
      contrast: contrast * k,
      saturation: saturation * k,
      warmth: warmth * k,
      tint: tint * k,
      glow: withGlow ? glow * k : 0,
      fade: fade * k,
      glowTint: glowTint,
      amount: k,
    );
  }

  /// What goes over the channel to the phone's filter (plain numbers).
  Map<String, double> toMap() => {
        'exposure': exposure,
        'lift': lift,
        'contrast': contrast,
        'saturation': saturation,
        'warmth': warmth,
        'tint': tint,
        'glow': glow,
        'fade': fade,
        'glowR': glowTint[0],
        'glowG': glowTint[1],
        'glowB': glowTint[2],
        'amount': amount,
      };
}

/// The four ordinary sliders of a look at one strength.
typedef BeautyLevels = ({double smooth, double whiten, double redness, double sharpness});

class BeautyLook {
  const BeautyLook({
    required this.id,
    required this.label,
    this.smooth = 0,
    this.whiten = 0,
    this.redness = 0,
    this.sharpness = 0,
    this.grade = BeautyGrade.none,
  });

  /// Stable key (kept in the code only: never shown, never stored).
  final String id;

  /// The name on the chip.
  final String label;

  final double smooth;
  final double whiten;
  final double redness;
  final double sharpness;
  final BeautyGrade grade;

  /// The four ordinary sliders this look sets, at [strength].
  BeautyLevels levels(double strength) {
    final k = strength.isNaN ? 0.0 : strength.clamp(0.0, 1.0).toDouble();
    return (smooth: smooth * k, whiten: whiten * k, redness: redness * k, sharpness: sharpness * k);
  }
}

/// Where a look starts: Glow and Rosy at 100% lighten and pink the skin a lot (owner's photos, 2026-11-27), 60% is a clearly visible but natural step.
const double kDefaultLookStrength = 0.6;

const kBeautyLooks = <BeautyLook>[
  // light smoothing and a clean brightness: the "nothing is done, you just look rested" look
  BeautyLook(
    id: 'natural',
    label: 'Natural',
    smooth: 0.30,
    whiten: 0.15,
    redness: 0.05,
    sharpness: 0.10,
    grade: BeautyGrade(exposure: 0.05, lift: 0.02, contrast: 0.05, saturation: 0.05, warmth: 0.015),
  ),
  // soft bloom, lifted shadows, radiant skin
  BeautyLook(
    id: 'glow',
    label: 'Glow',
    smooth: 0.60,
    whiten: 0.22,
    redness: 0.12,
    sharpness: 0.03,
    grade: BeautyGrade(
      exposure: 0.07,
      lift: 0.06,
      contrast: -0.05,
      saturation: 0.05,
      warmth: 0.025,
      glow: 0.70,
      fade: 0.03,
      glowTint: [1.0, 0.93, 0.85],
    ),
  ),
  // a healthy pink flush on the skin
  BeautyLook(
    id: 'rosy',
    label: 'Rosy',
    smooth: 0.38,
    whiten: 0.20,
    redness: 0.70,
    sharpness: 0.08,
    grade: BeautyGrade(
      exposure: 0.05,
      saturation: 0.06,
      warmth: 0.01,
      tint: 0.05,
      glow: 0.15,
      fade: 0.025,
      glowTint: [1.0, 0.88, 0.92],
    ),
  ),
  // golden-hour warmth
  BeautyLook(
    id: 'golden',
    label: 'Golden',
    smooth: 0.25,
    whiten: 0.10,
    redness: 0.15,
    sharpness: 0.10,
    grade: BeautyGrade(
      exposure: 0.04,
      lift: 0.02,
      contrast: 0.08,
      saturation: 0.10,
      warmth: 0.085,
      glow: 0.12,
      glowTint: [1.0, 0.85, 0.60],
    ),
  ),
  // neutral white balance and a brighter, crisper picture: the ring-light look for a dim room
  BeautyLook(
    id: 'studio',
    label: 'Studio',
    smooth: 0.25,
    whiten: 0.22,
    redness: 0.03,
    sharpness: 0.38,
    grade: BeautyGrade(exposure: 0.16, lift: 0.04, contrast: 0.14, warmth: -0.03),
  ),
];

/// The look with this [id], or null (no look = the four ordinary sliders only).
BeautyLook? beautyLookById(String? id) {
  if (id == null) return null;
  for (final look in kBeautyLooks) {
    if (look.id == id) return look;
  }
  return null;
}
