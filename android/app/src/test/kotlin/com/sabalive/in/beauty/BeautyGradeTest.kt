package com.sabalive.`in`.beauty

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertSame
import org.junit.Assert.assertTrue
import org.junit.Test

/** The colour stage of a beauty look, as the phone reads it from the app (owner, 2026-11-27). Runs on the JVM: `./gradlew :app:testDebugUnitTest`. */
class BeautyGradeTest {

    @Test fun noMapIsNoColourStage() {
        assertSame(BeautyGrade.NONE, BeautyGrade.fromMap(null))
        assertFalse(BeautyGrade.NONE.active)
        assertFalse(BeautyGrade.fromMap(emptyMap<String, Any>()).active)
    }

    @Test fun anEmptyMapKeepsTheBloomTintWhiteAndEverythingElseZero() {
        val g = BeautyGrade.fromMap(emptyMap<String, Any>())
        assertEquals(0f, g.exposure, 0f)
        assertEquals(0f, g.glow, 0f)
        assertEquals(1f, g.glowR, 0f)
        assertEquals(1f, g.glowG, 0f)
        assertEquals(1f, g.glowB, 0f)
        assertEquals(1f, g.amount, 0f)   // an app that sends no strength means "the whole look"
    }

    @Test fun readsTheValuesTheAppSends() {
        val g = BeautyGrade.fromMap(
            mapOf(
                "exposure" to 0.07, "lift" to 0.06, "contrast" to -0.05, "saturation" to 0.05, "warmth" to 0.025,
                "tint" to 0.0, "glow" to 0.7, "fade" to 0.03, "glowR" to 1.0, "glowG" to 0.93, "glowB" to 0.85,
            ),
        )
        assertTrue(g.active)
        assertEquals(0.07f, g.exposure, 1e-6f)
        assertEquals(-0.05f, g.contrast, 1e-6f)
        assertEquals(0.7f, g.glow, 1e-6f)
        assertEquals(0.93f, g.glowG, 1e-6f)
        assertEquals(0.85f, g.glowB, 1e-6f)
    }

    @Test fun theStrengthIsReadAndHeldInsideZeroToOne() {
        assertEquals(0.3f, BeautyGrade.fromMap(mapOf("amount" to 0.3)).amount, 1e-6f)
        assertEquals(1f, BeautyGrade.fromMap(mapOf("amount" to 7.0)).amount, 0f)
        assertEquals(0f, BeautyGrade.fromMap(mapOf("amount" to -1.0)).amount, 0f)
    }

    @Test fun anIntegerOrAnUnknownKeyDoesNotBreakIt() {
        val g = BeautyGrade.fromMap(mapOf("exposure" to 0, "glow" to 1, "somethingNew" to "x"))
        assertEquals(0f, g.exposure, 0f)
        assertEquals(1f, g.glow, 0f)
        assertTrue(g.active)   // glow 1
    }

    @Test fun everyValueIsHeldInsideASaneRange() {
        val g = BeautyGrade.fromMap(
            mapOf(
                "exposure" to 9.0, "lift" to -3.0, "contrast" to -9.0, "saturation" to 9.0, "warmth" to 9.0,
                "tint" to 9.0, "glow" to 9.0, "fade" to 9.0, "glowR" to -2.0, "glowG" to 5.0,
            ),
        )
        assertEquals(0.5f, g.exposure, 0f)
        assertEquals(0f, g.lift, 0f)
        assertEquals(-0.5f, g.contrast, 0f)
        assertEquals(0.5f, g.saturation, 0f)
        assertEquals(0.2f, g.warmth, 0f)
        assertEquals(0.3f, g.tint, 0f)
        assertEquals(1f, g.glow, 0f)
        assertEquals(0.15f, g.fade, 0f)
        assertEquals(0f, g.glowR, 0f)
        assertEquals(1f, g.glowG, 0f)
    }

    @Test fun aNaNOrATextIsTheFallback() {
        val g = BeautyGrade.fromMap(mapOf("exposure" to Double.NaN, "glow" to "high", "glowR" to Double.NaN))
        assertEquals(0f, g.exposure, 0f)
        assertEquals(0f, g.glow, 0f)
        assertEquals(1f, g.glowR, 0f)
        assertFalse(g.active)
    }

    @Test fun activeSaysWhetherAnythingWouldChangeThePicture() {
        assertFalse(BeautyGrade(exposure = 0.0005f).active)
        assertTrue(BeautyGrade(exposure = 0.05f).active)
        assertTrue(BeautyGrade(exposure = -0.05f).active)
        assertTrue(BeautyGrade(warmth = -0.03f).active)
        assertTrue(BeautyGrade(fade = 0.025f).active)
        assertTrue(BeautyGrade(tint = 0.05f).active)
        // only the bloom's colour changing is not a change
        assertFalse(BeautyGrade(glowR = 0.5f).active)
    }
}
