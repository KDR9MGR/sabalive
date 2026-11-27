package com.sabalive.`in`.beauty

/**
 * The colour stage of a look (lib/services/beauty_looks.dart), already multiplied by the strength by the app: this class only holds the numbers, keeps each one inside a
 * sane range (a wrong number from the app can never blow the picture out) and says whether the stage would change anything. Plain Kotlin, no Android types, so a JVM test covers it.
 *
 * Meaning of each value (all 0 = the stage is off): see the fragment shader in [BeautyVideoProcessor].
 */
class BeautyGrade(
    val exposure: Float = 0f,
    val lift: Float = 0f,
    val contrast: Float = 0f,
    val saturation: Float = 0f,
    val warmth: Float = 0f,
    val tint: Float = 0f,
    val glow: Float = 0f,
    val fade: Float = 0f,
    val glowR: Float = 1f,
    val glowG: Float = 1f,
    val glowB: Float = 1f,
    /** The strength the app scaled the values by (0..1); the shader fades its highlight shoulder in with it. */
    val amount: Float = 1f,
) {
    /** True when at least one value would change a picture. */
    val active: Boolean
        get() = Math.abs(exposure) > EPS || lift > EPS || Math.abs(contrast) > EPS || Math.abs(saturation) > EPS ||
            Math.abs(warmth) > EPS || tint > EPS || glow > EPS || fade > EPS

    companion object {
        private const val EPS = 0.001f

        val NONE = BeautyGrade()

        private fun num(map: Map<*, *>, key: String, lo: Float, hi: Float, fallback: Float): Float {
            val v = (map[key] as? Number)?.toFloat() ?: return fallback
            if (v.isNaN()) return fallback
            return Math.max(lo, Math.min(hi, v))
        }

        /** Reads the map the app sends over the channel; a missing or broken map is "no colour stage". */
        fun fromMap(map: Map<*, *>?): BeautyGrade {
            if (map == null) return NONE
            return BeautyGrade(
                exposure = num(map, "exposure", -0.5f, 0.5f, 0f),
                lift = num(map, "lift", 0f, 0.3f, 0f),
                contrast = num(map, "contrast", -0.5f, 0.5f, 0f),
                saturation = num(map, "saturation", -0.5f, 0.5f, 0f),
                warmth = num(map, "warmth", -0.2f, 0.2f, 0f),
                tint = num(map, "tint", 0f, 0.3f, 0f),
                glow = num(map, "glow", 0f, 1f, 0f),
                fade = num(map, "fade", 0f, 0.15f, 0f),
                glowR = num(map, "glowR", 0f, 1f, 1f),
                glowG = num(map, "glowG", 0f, 1f, 1f),
                glowB = num(map, "glowB", 0f, 1f, 1f),
                amount = num(map, "amount", 0f, 1f, 1f),
            )
        }
    }
}
