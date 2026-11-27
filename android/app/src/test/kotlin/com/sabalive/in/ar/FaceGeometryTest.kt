package com.sabalive.`in`.ar

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** Landmarks -> the face the filters use. The synthetic face is turned by known angles and the geometry must read the same angles back. */
class FaceGeometryTest {
    private val w = 720f
    private val h = 1280f

    private fun face(yaw: Float = 0f, pitch: Float = 0f, roll: Float = 0f, e: Expression = Expression()): FaceFrame =
        FaceGeometry.fromLandmarks(SyntheticFace.landmarks(yaw, pitch, roll, w, h), w, h, e)!!

    @Test fun aFrontalFaceHasTheIdentityAxes() {
        val f = face()
        assertEquals(1f, f.ex.x, 1e-3f); assertEquals(0f, f.ex.y, 1e-3f)
        assertEquals(1f, f.ey.y, 0.02f)
        assertEquals(1f, f.ez.z, 0.02f)
        assertEquals(0f, f.roll, 1e-3f)
        assertEquals(0f, f.yaw, 0.05f)
        assertEquals(0f, f.pitch, 0.05f)
        assertEquals(0.45f * w, f.faceW, 1f)
        assertTrue(f.faceH > f.faceW)
    }

    @Test fun rollIsReadBack() {
        for (roll in listOf(-0.6f, -0.2f, 0.3f, 0.7f)) assertEquals("roll $roll", roll, face(roll = roll).roll, 0.02f)
    }

    @Test fun yawIsReadBackWithItsSign() {
        for (yaw in listOf(-0.6f, -0.3f, 0.3f, 0.6f)) assertEquals("yaw $yaw", yaw, face(yaw = yaw).yaw, 0.06f)
        // turning to the picture's right moves the nose right
        val right = SyntheticFace.landmarks(yaw = 0.5f, width = w, height = h)
        assertTrue(right[Lm.NOSE * 3] > 0.5f)
        val left = SyntheticFace.landmarks(yaw = -0.5f, width = w, height = h)
        assertTrue(left[Lm.NOSE * 3] < 0.5f)
    }

    @Test fun pitchIsReadBackWithItsSign() {
        for (pitch in listOf(-0.4f, -0.2f, 0.2f, 0.4f)) assertEquals("pitch $pitch", pitch, face(pitch = pitch).pitch, 0.06f)
        // looking up moves the nose up the picture (a smaller y)
        val up = SyntheticFace.landmarks(pitch = 0.4f, width = w, height = h)
        val level = SyntheticFace.landmarks(width = w, height = h)
        assertTrue(up[Lm.NOSE * 3 + 1] < level[Lm.NOSE * 3 + 1])
    }

    @Test fun theAxesStayAProperRightHandedFrame() {
        for ((yaw, pitch, roll) in listOf(Triple(0.4f, 0.2f, -0.3f), Triple(-0.6f, -0.3f, 0.5f), Triple(0f, 0.4f, 0.1f))) {
            val f = face(yaw, pitch, roll)
            assertEquals(1f, f.ex.length(), 1e-4f); assertEquals(1f, f.ey.length(), 1e-4f); assertEquals(1f, f.ez.length(), 1e-4f)
            assertEquals(0f, f.ex.dot(f.ey), 1e-4f)
            val c = f.ex.cross(f.ey)
            assertEquals(0f, (c - f.ez).length(), 1e-4f)
        }
    }

    @Test fun eyesAreOrderedByThePicture() {
        val f = face()
        assertTrue(f.eyeL.x < f.eyeR.x)
        assertTrue(f.cheekL.x < f.cheekR.x)
        assertTrue(f.templeL.x < f.templeR.x)
        // a mirrored picture (the two sides swapped) gives the same order and the same head axes
        val lm = SyntheticFace.landmarks(width = w, height = h)
        for (i in 0 until 478) lm[i * 3] = 1f - lm[i * 3]
        val m = FaceGeometry.fromLandmarks(lm, w, h, Expression())!!
        assertTrue(m.eyeL.x < m.eyeR.x)
        assertTrue(m.ex.x > 0f)
    }

    @Test fun headTopIsAboveTheForeheadAlongTheFacesOwnUp() {
        val f = face()
        assertTrue(f.headTop.y < f.forehead.y)
        val tilted = face(roll = 0.5f)
        // for a head tilted clockwise the top of the head moves to the right of the forehead
        assertTrue(tilted.headTop.x > tilted.forehead.x)
    }

    @Test fun tooFewOrBrokenLandmarksGiveNothing() {
        assertNull(FaceGeometry.fromLandmarks(FloatArray(30), w, h, Expression()))
        val bad = SyntheticFace.landmarks(width = w, height = h); bad[Lm.CHIN * 3] = Float.NaN
        assertNull(FaceGeometry.fromLandmarks(bad, w, h, Expression()))
        assertNull(FaceGeometry.fromLandmarks(SyntheticFace.landmarks(width = w, height = h), 0f, h, Expression()))
        // all landmarks in one spot: a face of no size
        assertNull(FaceGeometry.fromLandmarks(FloatArray(478 * 3) { 0.5f }, w, h, Expression()))
    }

    @Test fun squashFollowsTheTurnOfTheHead() {
        assertEquals(1f, face().squashX, 0.01f)
        val turned = face(yaw = 0.8f)
        assertTrue(turned.squashX < 0.8f)
        assertTrue(turned.squashX > 0.55f)
    }

    @Test fun atMovesInFaceUnits() {
        val f = FaceFrame.frontal(720f, 1280f, 300f)
        val p = f.at(Vec3(100f, 100f, 0f), 0.5f, -0.5f, 1f)
        assertEquals(250f, p.x, 1e-3f)
        assertEquals(100f - 0.5f * f.faceH, p.y, 1e-3f)
        assertEquals(300f, p.z, 1e-3f)
    }

    @Test fun smootherFadesInHoldsAndFadesOut() {
        val s = FaceSmoother()
        val f = face()
        assertNull(s.step(0.033f))                  // nothing seen yet
        s.submit(f)
        val first = s.step(0.033f)
        assertNotNull(first)
        assertTrue(first!!.presence in 0.01f..0.5f)  // fading in
        var last = first
        repeat(10) { last = s.step(0.033f) }
        assertEquals(1f, last!!.presence, 1e-4f)
        // the face is lost: it is held for a moment, then faded out, then gone
        var seen = true
        var frames = 0
        while (seen && frames < 200) { frames++; seen = s.step(0.033f) != null }
        assertTrue(frames in 10..40)                 // about 0.45 s hold + 0.3 s fade
        assertNull(s.step(0.033f))
    }

    @Test fun smootherFollowsTheNewestFaceWithoutJumping() {
        val s = FaceSmoother()
        val a = FaceGeometry.fromLandmarks(SyntheticFace.landmarks(cx = 0.4f, width = w, height = h), w, h, Expression())!!
        val b = FaceGeometry.fromLandmarks(SyntheticFace.landmarks(cx = 0.6f, width = w, height = h), w, h, Expression())!!
        // the tracker keeps reporting the face, about every other drawn frame
        repeat(30) { i -> if (i % 2 == 0) s.submit(a); s.step(0.033f) }
        s.submit(b)
        val one = s.step(0.033f)!!
        assertTrue("moved part of the way", one.center.x > a.center.x + 1f && one.center.x < b.center.x - 1f)
        repeat(30) { i -> if (i % 2 == 0) s.submit(b); s.step(0.033f) }
        assertEquals(b.center.x, s.step(0.033f)!!.center.x, 2f)
    }
}
