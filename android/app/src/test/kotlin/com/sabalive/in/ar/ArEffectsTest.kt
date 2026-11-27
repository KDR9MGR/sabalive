package com.sabalive.`in`.ar

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** Remembers what an effect drew. */
class RecordingCanvas(override val width: Float = 720f, override val height: Float = 1280f) : ArCanvas {
    class S(val sprite: ArSprite, val cx: Float, val cy: Float, val w: Float, val h: Float, val rot: Float, val alpha: Float, val tint: Tint, val additive: Boolean, val depth: Float)
    class M(val model: ArModel, val matrix: FloatArray, val style: MeshStyle)
    val sprites = ArrayList<S>()
    val meshes = ArrayList<M>()
    override fun sprite(sprite: ArSprite, cx: Float, cy: Float, w: Float, h: Float, rotation: Float, alpha: Float, tint: Tint, additive: Boolean, depth: Float) {
        sprites.add(S(sprite, cx, cy, w, h, rotation, alpha, tint, additive, depth))
    }
    override fun mesh(model: ArModel, matrix: FloatArray, style: MeshStyle) { meshes.add(M(model, matrix, style)) }
    var occluders = 0
    override fun occluder(matrix: FloatArray) { occluders++ }
    fun clear() { sprites.clear(); meshes.clear(); occluders = 0 }
}

class ArEffectsTest {
    private val w = 720f
    private val h = 1280f

    private fun face(yaw: Float = 0f, pitch: Float = 0f, roll: Float = 0f, e: Expression = Expression(), faceWidth: Float = 0.45f, presence: Float = 1f): FaceFrame =
        FaceGeometry.fromLandmarks(SyntheticFace.landmarks(yaw, pitch, roll, w, h, faceWidth), w, h, e, presence)!!

    /** Draws [frames] frames at 30 per second and returns the canvas of the last one. */
    private fun run(id: String, f: FaceFrame, frames: Int = 60): RecordingCanvas {
        val fx = ArEffects.create(id)!!
        val c = RecordingCanvas(w, h)
        for (i in 0 until frames) { c.clear(); fx.render(c, f, i / 30f, 1f / 30f) }
        return c
    }

    private fun smiling() = Expression(smile = 0.8f, jawOpen = 0.1f)
    private fun kissing() = Expression(pucker = 0.8f)

    @Test fun twelveFiltersWithStableIdsAndNoOthers() {
        assertEquals(12, ArEffects.ids.size)
        assertEquals(12, ArEffects.ids.toSet().size)
        for (id in ArEffects.ids) assertEquals(id, ArEffects.create(id)!!.id)
        assertNull(ArEffects.create("nope"))
        assertNull(ArEffects.create(""))
    }

    @Test fun everyFilterDrawsSomethingSaneForAnyHeadPose() {
        val poses = listOf(face(), face(yaw = 0.6f), face(yaw = -0.6f, roll = 0.3f), face(pitch = 0.4f), face(pitch = -0.4f, roll = -0.5f), face(faceWidth = 0.2f), face(faceWidth = 0.8f))
        for (id in ArEffects.ids) for ((n, f) in poses.withIndex()) {
            val expr = if (id == "heart_eyes") smiling() else if (id == "kiss_hearts") kissing() else Expression()
            val pose = FaceGeometry.fromLandmarks(SyntheticFace.landmarks(f.yaw, f.pitch, f.roll, w, h, f.faceW / w), w, h, expr)!!
            val c = run(id, pose)
            assertTrue("$id pose $n draws something", c.sprites.isNotEmpty() || c.meshes.isNotEmpty())
            for (s in c.sprites) {
                assertTrue("$id: finite numbers", listOf(s.cx, s.cy, s.w, s.h, s.rot, s.alpha).all { !it.isNaN() && !it.isInfinite() })
                assertTrue("$id: alpha 0..1", s.alpha in 0f..1.0001f)
                assertTrue("$id: a size", s.w > 0f && s.h > 0f)
            }
            for (m in c.meshes) assertTrue("$id: finite matrix", m.matrix.all { !it.isNaN() && !it.isInfinite() })
        }
    }

    @Test fun nothingIsDrawnForAFaceThatIsFadedOut() {
        for (id in ArEffects.ids) {
            val c = run(id, face(e = Expression(smile = 1f, pucker = 1f), presence = 0f), frames = 20)
            assertTrue("$id draws nothing visible at presence 0", c.sprites.all { it.alpha <= 0.001f } && c.meshes.all { it.style.alpha <= 0.001f })
        }
    }

    @Test fun halfPresenceNeverDrawsMoreThanHalfOpaque() {
        for (id in ArEffects.ids) {
            val expr = if (id == "heart_eyes") smiling() else if (id == "kiss_hearts") kissing() else Expression()
            val c = run(id, face(e = expr, presence = 0.5f))
            for (s in c.sprites) assertTrue("$id sprite alpha ${s.alpha}", s.alpha <= 0.5001f)
            for (m in c.meshes) assertTrue("$id mesh alpha ${m.style.alpha}", m.style.alpha <= 0.5001f)
        }
    }

    @Test fun filtersScaleWithTheFace() {
        for (id in listOf("heart_sunglasses", "flower_crown", "halo")) {
            val small = run(id, face(faceWidth = 0.25f)).sprites.maxOf { it.w }
            val big = run(id, face(faceWidth = 0.50f)).sprites.maxOf { it.w }
            assertEquals("$id", 2f, big / small, 0.1f)
        }
        val s1 = run("crown_3d", face(faceWidth = 0.25f)).meshes[0].matrix
        val s2 = run("crown_3d", face(faceWidth = 0.50f)).meshes[0].matrix
        assertEquals(2f, s2[0] / s1[0], 0.05f)
    }

    // ── face effects

    @Test fun heartEyesAppearOnlyWhileSmiling() {
        val still = run("heart_eyes", face())
        assertTrue("a neutral face gets no hearts", still.sprites.isEmpty())
        val f = face(e = smiling())
        val c = run("heart_eyes", f)
        val big = c.sprites.filter { it.sprite == ArSprite.HEART && Math.abs(it.cx - f.eyeL.x) < 5f && Math.abs(it.cy - f.eyeL.y) < 5f }
        val bigR = c.sprites.filter { it.sprite == ArSprite.HEART && Math.abs(it.cx - f.eyeR.x) < 5f && Math.abs(it.cy - f.eyeR.y) < 5f }
        assertTrue("a heart on the left eye", big.isNotEmpty())
        assertTrue("a heart on the right eye", bigR.isNotEmpty())
        assertTrue("hearts rise from the eyes", c.sprites.count { it.sprite == ArSprite.HEART } > 4)
    }

    @Test fun heartEyesFadeWhenTheSmileEnds() {
        val fx = ArEffects.create("heart_eyes")!!
        val c = RecordingCanvas(w, h)
        for (i in 0 until 40) { c.clear(); fx.render(c, face(e = smiling()), i / 30f, 1f / 30f) }
        assertTrue(c.sprites.isNotEmpty())
        // the smile ends: the big hearts fade within a second and the rising ones are gone after their life
        for (i in 40 until 120) { c.clear(); fx.render(c, face(), i / 30f, 1f / 30f) }
        assertTrue(c.sprites.isEmpty())
    }

    @Test fun kissHeartsFlyOutOfTheMouthOnlyForAKiss() {
        assertTrue(run("kiss_hearts", face()).sprites.isEmpty())
        assertTrue(run("kiss_hearts", face(e = Expression(smile = 0.9f))).sprites.isEmpty())
        val f = face(e = kissing())
        val c = run("kiss_hearts", f, frames = 50)
        assertTrue(c.sprites.size >= 2)
        assertTrue("they leave upward", c.sprites.any { it.cy < f.mouth.y - 20f })
        assertTrue("they grow as they fly", c.sprites.maxOf { it.w } > f.faceW * 0.12f)
        assertTrue("the pool is bounded", c.sprites.size <= 24)
    }

    @Test fun sparkleCheeksTwinkleOnBothCheeks() {
        val f = face()
        val c = run("sparkle_cheeks", f, frames = 45)
        assertTrue(c.sprites.all { it.additive })
        val nearL = c.sprites.count { Math.hypot((it.cx - f.cheekL.x).toDouble(), (it.cy - f.cheekL.y).toDouble()) < f.faceW * 0.3 }
        val nearR = c.sprites.count { Math.hypot((it.cx - f.cheekR.x).toDouble(), (it.cy - f.cheekR.y).toDouble()) < f.faceW * 0.3 }
        assertTrue(nearL >= 1 && nearR >= 1)
        // a laugh adds a burst
        val laugh = run("sparkle_cheeks", face(e = Expression(smile = 1f, jawOpen = 0.8f)), frames = 45)
        assertTrue(laugh.sprites.size > c.sprites.size)
    }

    // ── accessories

    @Test fun heartSunglassesSitOnTheEyesAndTurnWithTheHead() {
        val f = face(roll = 0.3f)
        val s = run("heart_sunglasses", f).sprites.single()
        assertEquals(ArSprite.HEART_GLASSES, s.sprite)
        assertEquals(f.eyeMid.x, s.cx, 1.5f)
        assertEquals(f.eyeMid.y, s.cy, f.faceW * 0.1f)
        assertEquals(0.3f, s.rot, 0.03f)
        // the gap between the lens centres (0.414 of the picture) is the gap between the eyes
        assertEquals(f.eyeDistance, s.w * 0.414f / f.squashX, f.eyeDistance * 0.05f)
    }

    @Test fun flowerCrownSitsAboveTheForehead() {
        val f = face()
        val s = run("flower_crown", f).sprites.single()
        assertEquals(ArSprite.FLOWER_WREATH, s.sprite)
        assertTrue(s.cy < f.forehead.y)
        assertEquals(f.forehead.x, s.cx, f.faceW * 0.05f)
        assertTrue(s.w > f.faceW)
    }

    @Test fun pearlHeadbandIsAStringOfPearlsOverTheHead() {
        val f = face()
        val c = run("pearl_headband", f)
        assertEquals(19, c.sprites.size)
        assertTrue(c.sprites.all { it.sprite == ArSprite.PEARL })
        assertTrue("the arc rises above the forehead", c.sprites.minOf { it.cy } < f.forehead.y - f.faceH * 0.1f)
        assertTrue("it spans the head", c.sprites.maxOf { it.cx } - c.sprites.minOf { it.cx } > f.faceW * 0.9f)
        assertTrue("the ends come down the sides", c.sprites.maxOf { it.cy } > f.forehead.y)
    }

    // ── 3D

    @Test fun crownStandsOnTheHeadAndTurnsWithIt() {
        val f = face()
        val m = run("crown_3d", f).meshes.single()
        assertEquals(ArModel.CROWN, m.model)
        assertTrue("its base is above the forehead", m.matrix[13] < f.forehead.y)
        val turned = face(yaw = 0.7f)
        val mt = run("crown_3d", turned).meshes.single()
        assertTrue("a turned head turns the crown (its x axis gets a depth part)", Math.abs(mt.matrix[2]) > 0.1f * mt.matrix[0])
    }

    @Test fun butterflyFlapsAndStaysByTheHead() {
        val f = face()
        val fx = ArEffects.create("butterfly_3d")!!
        val c = RecordingCanvas(w, h)
        val morphs = ArrayList<Float>()
        for (i in 0 until 90) { c.clear(); fx.render(c, f, i / 30f, 1f / 30f); morphs.add(c.meshes.single().style.morph) }
        assertTrue(morphs.all { it in 0f..1f })
        assertTrue("the wings move", morphs.max() - morphs.min() > 0.3f)
        val m = c.meshes.single()
        assertTrue("near the head's top, to one side", Math.hypot((m.matrix[12] - f.headTop.x).toDouble(), (m.matrix[13] - f.headTop.y).toDouble()) < f.faceW)
    }

    @Test fun glassesAreAFrameThenATintedLensOnTheEyes() {
        val f = face()
        val c = run("glasses_3d", f)
        assertEquals(listOf(ArModel.GLASSES_FRAME, ArModel.GLASSES_LENS), c.meshes.map { it.model })
        assertEquals(1f, c.meshes[0].style.alpha, 1e-4f)
        assertTrue("the lens is see-through", c.meshes[1].style.alpha < 0.6f)
        assertEquals(f.eyeMid.x, c.meshes[0].matrix[12], 2f)
        assertEquals(f.eyeMid.y, c.meshes[0].matrix[13], 2f)
    }

    // ── head tracking

    @Test fun haloFloatsAboveTheHeadAndFollowsIt() {
        val fx = ArEffects.create("halo")!!
        val c = RecordingCanvas(w, h)
        var f = face(); for (i in 0 until 40) { c.clear(); fx.render(c, f, i / 30f, 1f / 30f) }
        val above = c.sprites.last()
        assertTrue(above.cy < f.forehead.y - f.faceH * 0.1f)
        // the head moves right: the halo follows, a little late
        f = FaceGeometry.fromLandmarks(SyntheticFace.landmarks(width = w, height = h, cx = 0.65f), w, h, Expression())!!
        c.clear(); fx.render(c, f, 2f, 1f / 30f)
        val lag = c.sprites.last().cx
        assertTrue("it has not jumped all the way", lag < f.headTop.x - 2f)
        for (i in 0 until 40) { c.clear(); fx.render(c, f, 2f + i / 30f, 1f / 30f) }
        assertEquals(f.headTop.x, c.sprites.last().cx, 3f)
    }

    @Test fun sixHeartsOrbitAndTheHeadHidesTheOnesBehindIt() {
        val f = face()
        val fx = ArEffects.create("orbiting_hearts")!!
        val c = RecordingCanvas(w, h)
        var behind = 0; var inFront = 0
        for (i in 0 until 200) {
            c.clear(); fx.render(c, f, i / 30f, 1f / 30f)
            assertEquals(6, c.sprites.size)
            assertEquals("the head is put in the depth buffer first", 1, c.occluders)
            behind += c.sprites.count { it.depth > f.eyeMid.z }
            inFront += c.sprites.count { it.depth < f.eyeMid.z }
        }
        assertTrue("some pass behind the head (the head hides them)", behind > 200)
        assertTrue("some pass in front of it", inFront > 200)
    }

    @Test fun petalsFallAroundTheHeadAndMoveWithIt() {
        val f = face()
        val c = run("drifting_petals", f, frames = 90)
        assertTrue(c.sprites.size in 8..30)
        assertTrue(c.sprites.all { it.sprite == ArSprite.PETAL })
        // they live in face units: the same petals on a head moved 100 px to the right are 100 px to the right
        val a = RecordingCanvas(w, h); val b = RecordingCanvas(w, h)
        val fa = ArEffects.create("drifting_petals")!!; val fb = ArEffects.create("drifting_petals")!!
        val f2 = FaceGeometry.fromLandmarks(SyntheticFace.landmarks(width = w, height = h, cx = 0.5f + 100f / w), w, h, Expression())!!
        for (i in 0 until 45) { a.clear(); b.clear(); fa.render(a, f, i / 30f, 1f / 30f); fb.render(b, f2, i / 30f, 1f / 30f) }
        assertEquals(a.sprites.size, b.sprites.size)
        for (i in a.sprites.indices) assertEquals(100f, b.sprites[i].cx - a.sprites[i].cx, 0.5f)
    }

    @Test fun faceUnitsHelperIsUsedConsistentlyForTilt() {
        // a tilted head: a halo's picture is turned by the tilt
        val s = run("halo", face(roll = 0.4f)).sprites.last()
        assertEquals(0.4f, s.rot, 0.03f)
        assertFalse(s.rot.isNaN())
        assertNotNull(s)
    }
}
