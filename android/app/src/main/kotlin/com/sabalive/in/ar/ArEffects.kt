package com.sabalive.`in`.ar

import java.util.Random

/**
 * The 12 AR filters (owner, 2026-11-27: three each of Face Effects, Face Accessories, 3D Face Filters and Head Tracking). Every effect draws on an [ArCanvas] for the
 * smoothed [FaceFrame] of the moment, so the phone's GL renderer and the software renderer of the tests run exactly the same code. Positions are written in FACE UNITS
 * ([FaceFrame.at]: a face width to the right, a face height down, a face width toward the back of the head), which is what keeps every filter the right size for a face
 * near or far, tilted or turned.
 */
object ArEffects {
    /** Ids in the order of the picker. Keep in step with lib/services/ar_filters.dart. */
    val ids: List<String> = listOf(
        "heart_eyes", "kiss_hearts", "sparkle_cheeks",
        "heart_sunglasses", "flower_crown", "pearl_headband",
        "crown_3d", "butterfly_3d", "glasses_3d",
        "halo", "orbiting_hearts", "drifting_petals",
    )

    /** A fresh effect, or null for an id this build does not know. */
    fun create(id: String): ArEffect? = when (id) {
        "heart_eyes" -> HeartEyes()
        "kiss_hearts" -> KissHearts()
        "sparkle_cheeks" -> SparkleCheeks()
        "heart_sunglasses" -> HeartSunglasses()
        "flower_crown" -> FlowerCrown()
        "pearl_headband" -> PearlHeadband()
        "crown_3d" -> Crown3d()
        "butterfly_3d" -> Butterfly3d()
        "glasses_3d" -> Glasses3d()
        "halo" -> Halo()
        "orbiting_hearts" -> OrbitingHearts()
        "drifting_petals" -> DriftingPetals()
        else -> null
    }
}

// ───────────────────────────────────────────── small kit

/** A tiny fixed pool of moving pictures (hearts, sparkles, petals). Deterministic for a seed, so tests can count. */
internal class ParticlePool(capacity: Int, seed: Long) {
    class P {
        var x = 0f; var y = 0f
        var vx = 0f; var vy = 0f
        var rot = 0f; var vrot = 0f
        var age = 0f; var life = 1f
        var size = 0f; var size2 = 0f
        var seed = 0f
        var kind = 0
        var alive = false
    }

    val items = Array(capacity) { P() }
    private val rnd = Random(seed)

    fun rand(lo: Float, hi: Float): Float = lo + (hi - lo) * rnd.nextFloat()

    fun spawn(): P? {
        for (p in items) if (!p.alive) {
            p.alive = true
            p.age = 0f
            p.seed = rnd.nextFloat() * 6.2831855f
            return p
        }
        return null
    }

    fun alive(): Int = items.count { it.alive }

    /** Moves every living particle on by [dt] and calls [draw] for it; a particle past its life is released. */
    inline fun advance(dt: Float, draw: (P) -> Unit) {
        for (p in items) {
            if (!p.alive) continue
            p.age += dt
            if (p.age >= p.life) {
                p.alive = false
                continue
            }
            p.x += p.vx * dt
            p.y += p.vy * dt
            p.rot += p.vrot * dt
            draw(p)
        }
    }
}

/** Turns a rate (per second) into whole spawns per frame. */
internal class Emitter {
    private var carry = 0f
    fun due(dt: Float, perSecond: Float): Int {
        carry += dt * perSecond
        var n = 0
        while (carry >= 1f) { carry -= 1f; n++ }
        if (perSecond <= 0f) carry = 0f
        return n
    }
}

private fun fade(age: Float, life: Float, inTime: Float, outTime: Float): Float {
    val a = ArMathUtil.clamp01(age / inTime)
    val b = ArMathUtil.clamp01((life - age) / outTime)
    return Math.min(a, b)
}

/** Hides what is drawn behind the head from now on. */
private fun ArCanvas.head(face: FaceFrame) = occluder(ArHead.matrix(face))

private fun finite(vararg v: Float): Boolean {
    for (x in v) if (x.isNaN() || x.isInfinite()) return false
    return true
}

/** A sprite stuck to the face: turned with the head's tilt and squeezed by its turn. [wFace] is its width in face widths. */
private fun ArCanvas.onFace(
    sprite: ArSprite, f: FaceFrame, at: Vec3, wFace: Float, aspect: Float = 1f, alpha: Float = 1f, tint: Tint = Tint.WHITE,
    additive: Boolean = false, extraRotation: Float = 0f, follow: Boolean = true,
) {
    val w = wFace * f.faceW * (if (follow) f.squashX else 1f)
    val h = wFace * f.faceW * aspect * (if (follow) f.squashY else 1f)
    if (!finite(at.x, at.y, w, h)) return
    sprite(sprite, at.x, at.y, w, h, (if (follow) f.roll else 0f) + extraRotation, alpha, tint, additive)
}

// ───────────────────────────────────────────── 1-3: face effects (they react to the expression)

/** Hearts over the eyes, and little hearts rising from them, while the person smiles. */
internal class HeartEyes : ArEffect {
    override val id = "heart_eyes"
    private var act = 0f
    private val pool = ParticlePool(28, 11)
    private val emitter = Emitter()

    override fun render(canvas: ArCanvas, face: FaceFrame, t: Float, dt: Float) {
        val target = ArMathUtil.smoothstep(0.22f, 0.55f, face.expression.smile)
        act += (target - act) * ArMathUtil.follow(dt, 0.10f)
        val up = face.up
        // rising hearts
        repeat(emitter.due(dt, if (act > 0.5f) 7f else 0f)) {
            for (eye in arrayOf(face.eyeL, face.eyeR)) {
                val p = pool.spawn() ?: return@repeat
                p.x = eye.x + pool.rand(-0.03f, 0.03f) * face.faceW
                p.y = eye.y + pool.rand(-0.03f, 0.02f) * face.faceH
                val speed = pool.rand(0.34f, 0.58f) * face.faceW
                p.vx = up.x * speed + pool.rand(-0.14f, 0.14f) * face.faceW
                p.vy = up.y * speed
                p.rot = pool.rand(-0.4f, 0.4f)
                p.vrot = pool.rand(-0.8f, 0.8f)
                p.life = pool.rand(0.9f, 1.3f)
                p.size = pool.rand(0.07f, 0.10f) * face.faceW
                p.size2 = p.size * 1.7f
                p.kind = if (pool.rand(0f, 1f) > 0.5f) 1 else 0
            }
        }
        pool.advance(dt) { p ->
            val k = p.age / p.life
            val s = ArMathUtil.mix(p.size, p.size2, k)
            canvas.sprite(ArSprite.HEART, p.x, p.y, s, s, p.rot, face.presence * fade(p.age, p.life, 0.12f, p.life * 0.5f), if (p.kind == 1) Tint.PINK else Tint.WHITE)
        }
        // the big hearts on the eyes
        val a = face.presence * act
        if (a > 0.01f) {
            val pulse = 1f + 0.10f * Math.sin(t * 10.0).toFloat()
            val size = face.eyeDistance * 0.60f * pulse * (0.55f + 0.45f * act)
            for (eye in arrayOf(face.eyeL, face.eyeR)) {
                if (!finite(eye.x, eye.y, size)) continue
                canvas.sprite(ArSprite.HEART, eye.x, eye.y, size * face.squashX.coerceAtLeast(0.55f), size, face.roll, a)
            }
        }
    }
}

/** Hearts fly out of the mouth when the person blows a kiss (lips pushed forward). */
internal class KissHearts : ArEffect {
    override val id = "kiss_hearts"
    private var act = 0f
    private val pool = ParticlePool(24, 23)
    private val emitter = Emitter()
    private var side = 1f

    override fun render(canvas: ArCanvas, face: FaceFrame, t: Float, dt: Float) {
        val kiss = Math.max(face.expression.pucker, face.expression.funnel * 0.8f)
        act += (ArMathUtil.smoothstep(0.28f, 0.60f, kiss) - act) * ArMathUtil.follow(dt, 0.08f)
        val up = face.up
        repeat(emitter.due(dt, if (act > 0.5f) 5.5f else 0f)) {
            val p = pool.spawn() ?: return@repeat
            // they leave from the corners of the mouth and fan out past the cheeks, one side after the other, so they never pile up on the nose
            side = -side
            p.x = face.mouth.x + side * pool.rand(0.04f, 0.10f) * face.faceW
            p.y = face.mouth.y
            val speed = pool.rand(0.75f, 1.15f) * face.faceW
            p.vx = side * speed * pool.rand(0.55f, 0.95f) + up.x * speed * 0.4f
            p.vy = up.y * speed * pool.rand(0.45f, 0.8f) - pool.rand(0.02f, 0.10f) * face.faceW
            p.rot = pool.rand(-0.5f, 0.5f)
            p.vrot = pool.rand(-1.1f, 1.1f)
            p.life = pool.rand(1.1f, 1.5f)
            p.size = pool.rand(0.08f, 0.11f) * face.faceW
            p.size2 = pool.rand(0.28f, 0.40f) * face.faceW
            p.kind = (pool.rand(0f, 3f)).toInt()
        }
        pool.advance(dt) { p ->
            val k = p.age / p.life
            val ease = 1f - (1f - k) * (1f - k)
            val s = ArMathUtil.mix(p.size, p.size2, ease)
            val tint = when (p.kind) { 0 -> Tint.WHITE; 1 -> Tint.PINK; else -> Tint.ROSE }
            canvas.sprite(ArSprite.HEART, p.x, p.y, s, s, p.rot, face.presence * fade(p.age, p.life, 0.10f, p.life * 0.45f), tint)
        }
    }
}

/** Twinkling sparkles and a soft blush on both cheeks; a burst when the person laughs. */
internal class SparkleCheeks : ArEffect {
    override val id = "sparkle_cheeks"
    private val pool = ParticlePool(30, 37)
    private val emitter = Emitter()
    private var laugh = 0f

    // fixed spots around a cheek, in face widths (a to the cheek's outside, b down)
    private val spots = arrayOf(floatArrayOf(-0.03f, -0.035f), floatArrayOf(0.05f, 0.01f), floatArrayOf(-0.015f, 0.055f), floatArrayOf(0.085f, -0.05f), floatArrayOf(0.02f, -0.075f))

    override fun render(canvas: ArCanvas, face: FaceFrame, t: Float, dt: Float) {
        val e = face.expression
        laugh += (ArMathUtil.smoothstep(0.35f, 0.7f, e.jawOpen * 0.5f + e.smile * 0.6f) - laugh) * ArMathUtil.follow(dt, 0.10f)
        val a = face.presence
        for ((side, cheek) in arrayOf(face.cheekL, face.cheekR).withIndex()) {
            val dir = if (side == 0) -1f else 1f
            // blush
            canvas.sprite(ArSprite.GLOW, cheek.x, cheek.y, face.faceW * 0.34f, face.faceW * 0.30f, face.roll, a * (0.20f + 0.10f * laugh), Tint.BLUSH, additive = true)
            for ((i, s) in spots.withIndex()) {
                val tw = Math.pow(Math.max(0.0, Math.sin(t * 2.7 + i * 1.9 + side * 0.8)), 2.0).toFloat()
                if (tw < 0.03f) continue
                val pos = face.at(cheek, s[0] * dir, s[1] * face.faceW / face.faceH, 0f)
                val size = face.faceW * 0.095f * (0.40f + 0.95f * tw) * (1f + 0.45f * laugh)
                if (!finite(pos.x, pos.y, size)) continue
                canvas.sprite(ArSprite.SPARKLE, pos.x, pos.y, size, size, t * 0.3f * dir + i, a * tw, Tint.WHITE, additive = true)
            }
            // a burst while laughing
            repeat(emitter.due(dt / 2f, if (laugh > 0.5f) 9f else 0f)) {
                val p = pool.spawn() ?: return@repeat
                p.x = cheek.x + pool.rand(-0.05f, 0.05f) * face.faceW
                p.y = cheek.y + pool.rand(-0.05f, 0.05f) * face.faceW
                val speed = pool.rand(0.25f, 0.55f) * face.faceW
                p.vx = dir * speed * pool.rand(0.3f, 1f)
                p.vy = -speed * pool.rand(0.2f, 1f)
                p.rot = pool.rand(0f, 3f)
                p.vrot = pool.rand(-1.5f, 1.5f)
                p.life = pool.rand(0.55f, 0.9f)
                p.size = pool.rand(0.05f, 0.11f) * face.faceW
                p.size2 = 0f
            }
        }
        pool.advance(dt) { p ->
            val k = p.age / p.life
            val s = p.size * (1f - k * 0.6f)
            canvas.sprite(ArSprite.SPARKLE, p.x, p.y, s, s, p.rot, a * fade(p.age, p.life, 0.08f, p.life * 0.6f), Tint.WHITE, additive = true)
        }
    }
}

// ───────────────────────────────────────────── 4-6: face accessories (flat pictures stuck to the face)

internal class HeartSunglasses : ArEffect {
    override val id = "heart_sunglasses"
    override fun render(canvas: ArCanvas, face: FaceFrame, t: Float, dt: Float) {
        // the picture's lens centres are 0.414 of its width apart: that gap sits on the eyes
        val w = face.eyeDistance / 0.414f
        val c = face.eyeMid
        val h = w / 2f
        if (!finite(c.x, c.y, w)) return
        canvas.sprite(ArSprite.HEART_GLASSES, c.x, c.y + h * 0.016f, w * face.squashX, h * face.squashY.coerceAtLeast(0.8f), face.roll, face.presence)
    }
}

internal class FlowerCrown : ArEffect {
    override val id = "flower_crown"
    override fun render(canvas: ArCanvas, face: FaceFrame, t: Float, dt: Float) {
        val at = face.at(face.forehead, 0f, -0.15f, 0.12f)
        canvas.onFace(ArSprite.FLOWER_WREATH, face, at, 1.36f, aspect = 200f / 640f, alpha = face.presence)
    }
}

/** A string of pearls over the top of the head, like a hair band. */
internal class PearlHeadband : ArEffect {
    override val id = "pearl_headband"
    override fun render(canvas: ArCanvas, face: FaceFrame, t: Float, dt: Float) {
        val n = 19
        val c0 = face.at(face.forehead, 0f, -0.02f, 0.0f)
        val rx = 0.53f
        val ry = 0.40f
        // from the left side, over the head, down to the right side; draw the ones farther back first
        val pts = ArrayList<Pair<Vec3, Float>>(n)
        for (i in 0 until n) {
            val u = i / (n - 1).toFloat()
            val th = (-0.13f + 1.26f * u) * Math.PI.toFloat()   // 0 = to the right, pi = to the left
            val cs = Math.cos(th.toDouble()).toFloat()
            val sn = Math.sin(th.toDouble()).toFloat()
            val p = c0 + face.ex * (-cs * rx * face.faceW) + face.ey * (-sn * ry * face.faceH) + face.ez * ((0.10f + 0.30f * cs * cs) * face.faceW)
            pts.add(Pair(p, sn))
        }
        pts.sortByDescending { it.first.z }
        canvas.head(face)
        for ((p, sn) in pts) {
            val size = face.faceW * (0.068f + 0.018f * Math.max(0f, sn))
            if (!finite(p.x, p.y, size)) continue
            canvas.sprite(ArSprite.PEARL, p.x, p.y, size, size, 0f, face.presence, depth = p.z)
        }
    }
}

// ───────────────────────────────────────────── 7-9: 3D face filters (models that turn with the head)

internal class Crown3d : ArEffect {
    override val id = "crown_3d"
    override fun render(canvas: ArCanvas, face: FaceFrame, t: Float, dt: Float) {
        val scale = face.faceW * 0.98f
        val origin = face.at(face.forehead, 0f, -0.15f, 0.30f)
        if (!finite(origin.x, origin.y, scale)) return
        // seen straight on the three prongs show; a little taller than the model so they read as a crown on a video of a head
        val local = Mat4.mul(Mat4.rotationX(0.06f), Mat4.scale(1f, 1.35f, 1f))
        val m = Mat4.mul(Mat4.onFace(origin, face.ex, face.ey, face.ez, scale), local)
        canvas.head(face)
        canvas.mesh(ArModel.CROWN, m, MeshStyle(0.93f, 0.72f, 0.36f, alpha = face.presence, specular = 0.9f, shininess = 38f, flatten = 0.55f))
    }
}

internal class Butterfly3d : ArEffect {
    override val id = "butterfly_3d"
    override fun render(canvas: ArCanvas, face: FaceFrame, t: Float, dt: Float) {
        val hover = Math.sin(t * 2.2).toFloat() * 0.012f
        val origin = face.at(face.headTop, 0.27f, 0.02f + hover, -0.05f)
        val scale = face.faceW * 0.60f
        if (!finite(origin.x, origin.y, scale)) return
        val flap = (0.30f + 0.30f * Math.sin(t * 10.5).toFloat()) * (if (Math.sin(t * 0.8) > 0.55) 0.35f else 1f)
        // the model's head points down its own y axis: turn it half way round so the head is up, then lean it as if it sat on the hair
        val local = Mat4.mul(Mat4.rotationZ(Math.PI.toFloat() - 0.45f + 0.07f * Math.sin(t * 1.7).toFloat()), Mat4.rotationX(-0.35f))
        val m = Mat4.mul(Mat4.onFace(origin, face.ex, face.ey, face.ez, scale), local)
        canvas.head(face)
        canvas.mesh(ArModel.BUTTERFLY, m, MeshStyle(alpha = face.presence, specular = 0.12f, shininess = 12f, morph = ArMathUtil.clamp01(flap)))
    }
}

internal class Glasses3d : ArEffect {
    override val id = "glasses_3d"
    override fun render(canvas: ArCanvas, face: FaceFrame, t: Float, dt: Float) {
        val scale = face.faceW * 1.00f
        val origin = face.eyeMid + face.ez * (-0.075f * face.faceW)
        if (!finite(origin.x, origin.y, scale)) return
        val m = Mat4.onFace(origin, face.ex, face.ey, face.ez, scale)
        canvas.head(face)
        canvas.mesh(ArModel.GLASSES_FRAME, m, MeshStyle(0.96f, 0.64f, 0.54f, alpha = face.presence, specular = 1.0f, shininess = 60f))
        canvas.mesh(ArModel.GLASSES_LENS, m, MeshStyle(0.36f, 0.12f, 0.20f, alpha = 0.42f * face.presence, specular = 0.7f, shininess = 70f))
    }
}

// ───────────────────────────────────────────── 10-12: head tracking (they float around the head and follow it)

internal class Halo : ArEffect {
    override val id = "halo"
    private var pos: Vec3? = null

    override fun render(canvas: ArCanvas, face: FaceFrame, t: Float, dt: Float) {
        val bob = Math.sin(t * 2.4).toFloat() * 0.012f
        val target = face.at(face.headTop, 0f, -0.145f + bob, 0.0f)
        // a floaty lag: the ring follows the head a little late
        val cur = pos ?: target
        val next = Vec3.mix(cur, target, ArMathUtil.follow(dt, 0.09f))
        pos = next
        val w = face.faceW * 0.98f
        val squash = ArMathUtil.clamp(0.30f - 0.40f * face.ez.y, 0.14f, 0.55f)
        if (!finite(next.x, next.y, w)) return
        val glow = 0.82f + 0.18f * Math.sin(t * 3.1).toFloat()
        canvas.sprite(ArSprite.HALO, next.x, next.y, w * face.squashX.coerceAtLeast(0.6f) * 1.25f, w * squash * 1.25f, face.roll, face.presence * 0.65f * glow, Tint.GOLD, additive = true)
        canvas.sprite(ArSprite.HALO, next.x, next.y, w * face.squashX.coerceAtLeast(0.6f), w * squash, face.roll, face.presence * glow)
    }
}

internal class OrbitingHearts : ArEffect {
    override val id = "orbiting_hearts"
    override fun render(canvas: ArCanvas, face: FaceFrame, t: Float, dt: Float) {
        val n = 6
        val centre = face.at(face.headTop, 0f, 0.015f, 0.05f)
        val turn = t * (2f * Math.PI.toFloat() / 5.5f)
        val items = ArrayList<FloatArray>(n)   // x, y, side (-1 front .. 1 back), index, z
        for (i in 0 until n) {
            val th = turn + i * (2f * Math.PI.toFloat() / n)
            val cs = Math.cos(th.toDouble()).toFloat()
            val sn = Math.sin(th.toDouble()).toFloat()
            val bob = Math.sin(t * 2.0 + i * 1.3).toFloat() * 0.01f
            val p = centre + face.ex * (cs * 0.72f * face.faceW) + face.ez * (sn * 0.55f * face.faceW) + face.up * ((sn * 0.12f + bob) * face.faceH)
            items.add(floatArrayOf(p.x, p.y, sn, i.toFloat(), p.z))
        }
        items.sortByDescending { it[2] }   // back first
        canvas.head(face)
        for (it in items) {
            val depth = it[2]
            val size = face.faceW * 0.17f * (1f - 0.25f * depth)
            val a = face.presence * (if (depth > 0f) 0.75f else 1f)
            if (a <= 0.01f || !finite(it[0], it[1], size, it[4])) continue
            val tint = when (it[3].toInt() % 3) { 0 -> Tint.WHITE; 1 -> Tint.PINK; else -> Tint.ROSE }
            // the head hides a heart that is behind it (its depth is the heart's own distance, not the picture plane)
            canvas.sprite(ArSprite.HEART, it[0], it[1], size, size, face.roll + 0.25f * Math.sin(t * 2.2 + it[3]).toFloat(), a, tint, depth = it[4])
        }
    }
}

/** Petals that fall around the head and move with it (their place is kept in face units). */
internal class DriftingPetals : ArEffect {
    override val id = "drifting_petals"
    private val pool = ParticlePool(30, 53)
    private val emitter = Emitter()
    private var primed = false

    private fun spawn(startedAt: Float) {
        val p = pool.spawn() ?: return
        p.x = pool.rand(-0.95f, 0.95f)          // face widths to the right
        p.y = -0.75f + startedAt                  // face heights down (above the head to start)
        p.vx = pool.rand(-0.04f, 0.04f)
        p.vy = pool.rand(0.20f, 0.34f)
        p.rot = pool.rand(0f, 6.28f)
        p.vrot = pool.rand(-1.4f, 1.4f)
        p.life = pool.rand(4.2f, 5.6f)
        p.size = pool.rand(0.10f, 0.15f)
        p.kind = (pool.rand(0f, 3f)).toInt()
        p.age = 0f
    }

    override fun render(canvas: ArCanvas, face: FaceFrame, t: Float, dt: Float) {
        if (!primed) {
            primed = true
            repeat(12) { spawn(pool.rand(0f, 1.3f)) }
        }
        repeat(emitter.due(dt, 4.5f)) { spawn(0f) }
        val origin = face.center
        pool.advance(dt) { p ->
            // sway side to side while falling
            val sway = Math.sin(p.age * 2.1 + p.seed).toFloat() * 0.10f
            val a = p.x + sway
            val pos = origin + face.ex * (a * face.faceW) + face.ey * (p.y * face.faceH)
            val flutter = 0.35f + 0.65f * Math.abs(Math.cos(p.age * 3.0 + p.seed)).toFloat()
            val size = p.size * face.faceW
            val alpha = face.presence * fade(p.age, p.life, 0.5f, 1.0f)
            val tint = when (p.kind) { 0 -> Tint.WHITE; 1 -> Tint.PINK; else -> Tint(1f, 0.86f, 0.92f) }
            if (finite(pos.x, pos.y, size)) canvas.sprite(ArSprite.PETAL, pos.x, pos.y, size * 0.8f * flutter, size, face.roll + p.rot, alpha, tint)
        }
    }
}
