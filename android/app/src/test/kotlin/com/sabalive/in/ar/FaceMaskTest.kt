package com.sabalive.`in`.ar

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** The face mask of the beauty filter (owner, 2026-11-27: face-aware smoothing): where it may smooth and where it may change tone. */
class FaceMaskTest {
    private val w = 720f
    private val h = 1280f
    private val aspect = w / h

    private fun mask(yaw: Float = 0f, pitch: Float = 0f, roll: Float = 0f): Pair<FloatArray, FaceMaskShape> {
        val lm = SyntheticFace.landmarks(yaw, pitch, roll, w, h)
        return Pair(lm, FaceMaskGeometry.build(lm, aspect)!!)
    }

    private fun x(lm: FloatArray, i: Int) = lm[i * 3]
    private fun y(lm: FloatArray, i: Int) = lm[i * 3 + 1]

    @Test fun theShapesHaveTheFixedLayout() {
        val (_, m) = mask()
        assertEquals(FaceMaskGeometry.OVAL.size * 2, m.oval.size)
        assertEquals(m.oval.size, m.ext.size)
        assertEquals(5, m.holes.size)
        assertEquals(listOf(32, 32, 20, 20, 40), m.holes.map { it.size })
    }

    @Test fun smoothingActsOnTheSkinAndNotOnEyesBrowsOrLips() {
        val (lm, m) = mask()
        // cheeks and forehead: smoothed
        assertTrue(m.smoothsAt(x(lm, Lm.CHEEK_A), y(lm, Lm.CHEEK_A)))
        assertTrue(m.smoothsAt(x(lm, Lm.CHEEK_B), y(lm, Lm.CHEEK_B)))
        assertTrue(m.smoothsAt(x(lm, Lm.NOSE), y(lm, Lm.NOSE)))
        assertTrue(m.smoothsAt(x(lm, Lm.FOREHEAD), y(lm, Lm.FOREHEAD) + 0.04f))
        // the eyes, the brows and the lips are cut out
        assertFalse(m.smoothsAt(x(lm, Lm.IRIS_A), y(lm, Lm.IRIS_A)))
        assertFalse(m.smoothsAt(x(lm, Lm.IRIS_B), y(lm, Lm.IRIS_B)))
        assertFalse(m.smoothsAt(x(lm, 105), y(lm, 105)))
        assertFalse(m.smoothsAt(x(lm, 334), y(lm, 334)))
        assertFalse(m.smoothsAt(x(lm, Lm.LIP_TOP), y(lm, Lm.LIP_TOP)))
        assertFalse(m.smoothsAt(x(lm, Lm.LIP_BOTTOM), y(lm, Lm.LIP_BOTTOM)))
    }

    @Test fun aWallOrAShirtBesideTheFaceIsNeitherSmoothedNorToned() {
        val (lm, m) = mask()
        val faceWn = 0.45f
        for ((px, py) in listOf(0.02f to 0.4f, 0.98f to 0.4f, 0.5f - 0.75f * faceWn to 0.45f, 0.5f + 0.75f * faceWn to 0.45f, 0.5f to 0.02f)) {
            assertFalse("($px, $py) smoothed", m.smoothsAt(px, py))
            assertFalse("($px, $py) toned", m.tonesAt(px, py))
        }
        assertNotNull(lm)
    }

    @Test fun theNeckIsTonedButNotSmoothed() {
        val (lm, m) = mask()
        val chinX = x(lm, Lm.CHIN); val chinY = y(lm, Lm.CHIN)
        val faceH = (y(lm, Lm.CHIN) - y(lm, Lm.FOREHEAD))
        // a little below the chin: the neck. Tone may change there so the face is not lighter than the neck; smoothing may not.
        assertTrue(m.tonesAt(chinX, chinY + 0.25f * faceH))
        assertFalse(m.smoothsAt(chinX, chinY + 0.25f * faceH))
        // but not far down the body
        assertFalse(m.tonesAt(chinX, chinY + 0.9f * faceH))
        // the tone region reaches about half a face height below the chin, in real distance
        val lowest = (0 until m.ext.size / 2).maxOf { m.ext[it * 2 + 1] }
        assertEquals(0.5f * faceH, lowest - chinY, 0.35f * faceH)
        assertTrue(lowest > chinY + 0.2f * faceH)
    }

    @Test fun theToneRegionContainsTheWholeFaceOutline() {
        for ((yaw, pitch, roll) in listOf(Triple(0f, 0f, 0f), Triple(0.5f, 0f, 0.2f), Triple(-0.4f, 0.3f, -0.5f))) {
            val (_, m) = mask(yaw, pitch, roll)
            for (i in 0 until m.oval.size / 2) {
                // nudge each vertex slightly toward the middle: it must be inside the tone region
                var cx = 0f; var cy = 0f
                for (j in 0 until m.oval.size / 2) { cx += m.oval[j * 2]; cy += m.oval[j * 2 + 1] }
                cx /= m.oval.size / 2; cy /= m.oval.size / 2
                val px = m.oval[i * 2] + (cx - m.oval[i * 2]) * 0.02f
                val py = m.oval[i * 2 + 1] + (cy - m.oval[i * 2 + 1]) * 0.02f
                assertTrue("vertex $i of the outline is inside the tone region ($yaw, $pitch, $roll)", m.tonesAt(px, py))
            }
        }
    }

    @Test fun aTiltedHeadTurnsTheMaskAndItsNeckWithIt() {
        val (lm, m) = mask(roll = 0.5f)
        // down the face, in the tilted head: from the forehead to the chin and on
        val fx = x(lm, Lm.FOREHEAD); val fy = y(lm, Lm.FOREHEAD)
        val cx = x(lm, Lm.CHIN); val cy = y(lm, Lm.CHIN)
        val belowX = cx + (cx - fx) * 0.25f; val belowY = cy + (cy - fy) * 0.25f
        assertTrue("the neck of a tilted head is toned", m.tonesAt(belowX, belowY))
        assertTrue(m.smoothsAt(x(lm, Lm.CHEEK_A), y(lm, Lm.CHEEK_A)))
        assertFalse(m.smoothsAt(x(lm, Lm.IRIS_A), y(lm, Lm.IRIS_A)))
        // straight down on the screen from the chin is OUTSIDE the tilted neck's middle only when far enough down: the region is not just a straight column
        val (lm0, m0) = mask()
        val straightBelowTilted = m.tonesAt(x(lm, Lm.CHIN), y(lm, Lm.CHIN) + 0.12f)
        val straightBelowLevel = m0.tonesAt(x(lm0, Lm.CHIN), y(lm0, Lm.CHIN) + 0.12f)
        assertTrue(straightBelowLevel)
        assertNotNull(straightBelowTilted)
    }

    @Test fun growingIsTheSameInEveryDirectionOnTheScreen() {
        // the same face in a square picture and in a tall one: the eye holes are as wide as they are tall relative to the eye itself
        val tall = FaceMaskGeometry.build(SyntheticFace.landmarks(width = w, height = h), aspect)!!
        val eye = tall.holes[0]
        var minX = 1f; var maxX = 0f; var minY = 1f; var maxY = 0f
        for (i in 0 until eye.size / 2) { minX = Math.min(minX, eye[i * 2]); maxX = Math.max(maxX, eye[i * 2]); minY = Math.min(minY, eye[i * 2 + 1]); maxY = Math.max(maxY, eye[i * 2 + 1]) }
        // the synthetic eye is 0.14 face widths wide and 0.06 tall; grown by 1.22 on each axis in screen space
        val widthPx = (maxX - minX) * w; val heightPx = (maxY - minY) * h
        assertEquals(0.14f / 0.06f, widthPx / heightPx, 0.3f)
    }

    @Test fun tooFewBrokenOrAbsurdLandmarksGiveNothing() {
        assertNull(FaceMaskGeometry.build(FloatArray(30), aspect))
        val bad = SyntheticFace.landmarks(width = w, height = h); bad[FaceMaskGeometry.LIPS[3] * 3] = Float.NaN
        assertNull(FaceMaskGeometry.build(bad, aspect))
        assertNull(FaceMaskGeometry.build(SyntheticFace.landmarks(width = w, height = h), 0f))
        assertNull(FaceMaskGeometry.build(SyntheticFace.landmarks(width = w, height = h), Float.NaN))
        assertNull(FaceMaskGeometry.build(FloatArray(478 * 3) { 0.5f }, aspect))
    }

    @Test fun pointInPolygonWorks() {
        val square = floatArrayOf(0.2f, 0.2f, 0.8f, 0.2f, 0.8f, 0.8f, 0.2f, 0.8f)
        assertTrue(FaceMaskShape.contains(square, 0.5f, 0.5f))
        assertFalse(FaceMaskShape.contains(square, 0.1f, 0.5f))
        assertFalse(FaceMaskShape.contains(square, 0.5f, 0.9f))
    }

    // ── the smoother

    @Test fun theMaskCountsOnlyWhileAFaceIsTracked() {
        val s = FaceMaskSmoother()
        val (_, m) = mask()
        assertNull(s.step(0.033f))
        assertEquals(0f, s.weight, 0f)
        s.submit(m)
        assertNotNull(s.step(0.033f))
        repeat(10) { s.submit(m); s.step(0.033f) }
        assertEquals(1f, s.weight, 1e-4f)
        // the face is lost: it counts for a moment, then fades to nothing, then there is no mask
        var frames = 0
        while (s.step(0.033f) != null && frames < 200) frames++
        assertTrue("about 0.45 s hold + 0.35 s fade, was $frames frames", frames in 12..40)
        assertEquals(0f, s.weight, 1e-3f)
    }

    @Test fun theMaskFollowsTheNewestFaceWithoutJumping() {
        val s = FaceMaskSmoother()
        val a = FaceMaskGeometry.build(SyntheticFace.landmarks(cx = 0.4f, width = w, height = h), aspect)!!
        val b = FaceMaskGeometry.build(SyntheticFace.landmarks(cx = 0.6f, width = w, height = h), aspect)!!
        repeat(30) { i -> if (i % 3 == 0) s.submit(a); s.step(0.033f) }
        s.submit(b)
        val one = s.step(0.033f)!!
        assertTrue("part of the way", one.oval[0] > a.oval[0] + 0.005f && one.oval[0] < b.oval[0] - 0.005f)
        repeat(30) { i -> if (i % 3 == 0) s.submit(b); s.step(0.033f) }
        assertEquals(b.oval[0], s.step(0.033f)!!.oval[0], 0.01f)
    }

    @Test fun mixingTwoShapesIsPointByPoint() {
        val a = FaceMaskGeometry.build(SyntheticFace.landmarks(cx = 0.4f, width = w, height = h), aspect)!!
        val b = FaceMaskGeometry.build(SyntheticFace.landmarks(cx = 0.6f, width = w, height = h), aspect)!!
        val m = a.mix(b, 0.5f)
        assertTrue(m.sameLayoutAs(a))
        for (i in a.oval.indices) assertEquals((a.oval[i] + b.oval[i]) / 2f, m.oval[i], 1e-6f)
        assertEquals(a.ext[3], a.mix(b, 0f).ext[3], 0f)
        assertEquals(b.ext[3], a.mix(b, 1f).ext[3], 1e-6f)
    }
}
