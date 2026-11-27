package com.sabalive.`in`.ar

import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** The maths under the AR filters: the camera-frame mapping (both directions), matrices, and the face axes. Runs on the JVM: `./gradlew :app:testDebugUnitTest`. */
class ArMathTest {
    private val eps = 1e-5f

    private fun assertPoint(expected: FloatArray, actual: FloatArray, tol: Float = eps) = assertArrayEquals(expected, actual, tol)

    @Test fun frameToUprightTurnsTheCornersClockwise() {
        // bottom-left origin, y up. A clockwise quarter turn sends bottom-left to top-left, top-left to top-right, and so on.
        val m = ArOrientation.frameToUpright(1)
        assertPoint(floatArrayOf(0f, 1f), Mat3.apply(m, 0f, 0f))
        assertPoint(floatArrayOf(1f, 1f), Mat3.apply(m, 0f, 1f))
        assertPoint(floatArrayOf(1f, 0f), Mat3.apply(m, 1f, 1f))
        assertPoint(floatArrayOf(0f, 0f), Mat3.apply(m, 1f, 0f))
        assertPoint(floatArrayOf(1f, 1f), Mat3.apply(ArOrientation.frameToUpright(2), 0f, 0f))
        assertPoint(floatArrayOf(1f, 0f), Mat3.apply(ArOrientation.frameToUpright(3), 0f, 0f))
        assertPoint(floatArrayOf(0.3f, 0.7f), Mat3.apply(ArOrientation.frameToUpright(0), 0.3f, 0.7f))
    }

    @Test fun fourQuarterTurnsAreNoTurn() {
        var m = Mat3.identity()
        repeat(4) { m = Mat3.mul(ArOrientation.frameToUpright(1), m) }
        assertArrayEquals(Mat3.identity(), m, eps)
        assertArrayEquals(ArOrientation.frameToUpright(0), ArOrientation.frameToUpright(4), 0f)
        assertArrayEquals(ArOrientation.frameToUpright(3), ArOrientation.frameToUpright(-1), 0f)
    }

    @Test fun displayToRawAndRawToDisplayAreExactInverses() {
        // a texture matrix like a camera's: a vertical flip and a scale, or a mirror
        val matrices = listOf(
            Mat3.identity(),
            floatArrayOf(1f, 0f, 0f, 0f, -1f, 1f, 0f, 0f, 1f),       // vertical flip
            floatArrayOf(-1f, 0f, 1f, 0f, 1f, 0f, 0f, 0f, 1f),       // mirror
            floatArrayOf(0.8f, 0f, 0.1f, 0f, -0.9f, 0.95f, 0f, 0f, 1f),
        )
        for (t in matrices) for (rotation in listOf(0, 90, 180, 270)) for (extra in 0..3) {
            val toRaw = ArOrientation.displayToRaw(t, rotation, extra)
            val toDisplay = ArOrientation.rawToDisplay(t, rotation, extra)
            assertNotNull(toDisplay)
            for ((x, y) in listOf(0.1f to 0.2f, 0.9f to 0.4f, 0.5f to 0.5f)) {
                val raw = Mat3.apply(toRaw, x, y)
                assertPoint(floatArrayOf(x, y), Mat3.apply(toDisplay!!, raw[0], raw[1]), 1e-4f)
            }
        }
    }

    @Test fun displayToRawUsesTheFramesOwnTextureMatrixAfterTheTurn() {
        // identity texture matrix, a 90 degree frame: the upright top-left corner reads the frame's bottom-left (the quarter turn's inverse)
        val raw = Mat3.apply(ArOrientation.displayToRaw(Mat3.identity(), 90), 0f, 1f)
        assertPoint(floatArrayOf(0f, 0f), raw)
        // the matrix is applied to the frame coordinates (u, v): a vertical flip then maps v -> 1 - v
        val flip = floatArrayOf(1f, 0f, 0f, 0f, -1f, 1f, 0f, 0f, 1f)
        assertPoint(floatArrayOf(0.25f, 0.9f), Mat3.apply(ArOrientation.displayToRaw(flip, 0), 0.25f, 0.1f))
    }

    @Test fun uprightSizeSwapsForQuarterTurns() {
        // a landscape sensor frame turned a quarter turn is a portrait picture
        assertEquals(Pair(720, 1280), ArOrientation.uprightSize(1280, 720, 90))
        assertEquals(Pair(720, 1280), ArOrientation.uprightSize(1280, 720, 270))
        assertEquals(Pair(1280, 720), ArOrientation.uprightSize(1280, 720, 0))
        assertEquals(Pair(1280, 720), ArOrientation.uprightSize(1280, 720, 180))
        // the auto-calibration's extra turns count
        assertEquals(Pair(1280, 720), ArOrientation.uprightSize(1280, 720, 90, 1))
        assertEquals(Pair(720, 1280), ArOrientation.uprightSize(1280, 720, 90, 2))
    }

    @Test fun invertRefusesASingularMatrixAndInvertsOthers() {
        assertNull(Mat3.invert(floatArrayOf(1f, 2f, 3f, 2f, 4f, 6f, 0f, 0f, 1f)))
        val m = floatArrayOf(2f, 1f, 5f, 0f, 3f, -1f, 0f, 0f, 1f)
        assertArrayEquals(Mat3.identity(), Mat3.mul(m, Mat3.invert(m)!!), eps)
    }

    @Test fun glLayoutIsColumnMajor() {
        val m = floatArrayOf(1f, 2f, 3f, 4f, 5f, 6f, 7f, 8f, 9f)
        assertArrayEquals(floatArrayOf(1f, 4f, 7f, 2f, 5f, 8f, 3f, 6f, 9f), Mat3.toGl(m), 0f)
    }

    @Test fun overlayProjectionPutsTheCornersOnTheClipEdgesWithYFlipped() {
        val p = Mat4.overlayProjection(720f, 1280f)
        assertEquals(-1f, p[0] * 0f + p[12], eps)         // left edge x = 0
        assertEquals(1f, p[0] * 720f + p[12], eps)         // right edge
        assertEquals(1f, p[5] * 0f + p[13], eps)           // top (y = 0) is clip +1
        assertEquals(-1f, p[5] * 1280f + p[13], eps)       // bottom is clip -1
    }

    @Test fun onFaceMapsModelAxesToTheFaceAxes() {
        // a frontal head: model +x -> right, model +y (up) -> screen up (-y), model +z (toward the viewer) -> toward the camera (-z)
        val m = Mat4.onFace(Vec3(100f, 200f, 0f), Vec3(1f, 0f, 0f), Vec3(0f, 1f, 0f), Vec3(0f, 0f, 1f), 50f)
        fun tf(x: Float, y: Float, z: Float) = floatArrayOf(
            m[0] * x + m[4] * y + m[8] * z + m[12], m[1] * x + m[5] * y + m[9] * z + m[13], m[2] * x + m[6] * y + m[10] * z + m[14],
        )
        assertPoint(floatArrayOf(150f, 200f, 0f), tf(1f, 0f, 0f))
        assertPoint(floatArrayOf(100f, 150f, 0f), tf(0f, 1f, 0f), 1e-3f)     // up on the model is up on the screen (y down)
        assertPoint(floatArrayOf(100f, 200f, -50f), tf(0f, 0f, 1f), 1e-3f)   // toward the viewer = smaller z
    }

    @Test fun onFaceIsAProperTurnForATiltedHead() {
        val roll = 0.5f
        val ex = Vec3(Math.cos(roll.toDouble()).toFloat(), Math.sin(roll.toDouble()).toFloat(), 0f)
        val ey = Vec3(-ex.y, ex.x, 0f)
        val ez = ex.cross(ey)
        val m = Mat4.onFace(Vec3.ZERO, ex, ey, ez, 1f)
        // determinant of the 3x3 part is +1 (no mirroring)
        val det = m[0] * (m[5] * m[10] - m[6] * m[9]) - m[4] * (m[1] * m[10] - m[2] * m[9]) + m[8] * (m[1] * m[6] - m[2] * m[5])
        assertEquals(1f, det, 1e-4f)
    }

    @Test fun followIsFrameRateIndependent() {
        val oneStep = 1f - ArMathUtil.follow(0.1f, 0.05f)
        val twoSteps = (1f - ArMathUtil.follow(0.05f, 0.05f)) * (1f - ArMathUtil.follow(0.05f, 0.05f))
        assertEquals(oneStep, twoSteps, 1e-5f)
        assertEquals(1f, ArMathUtil.follow(1f, 0f), 0f)
        assertTrue(ArMathUtil.clamp01(Float.NaN) == 0f)
    }
}
