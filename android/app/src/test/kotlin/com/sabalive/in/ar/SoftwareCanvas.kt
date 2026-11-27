package com.sabalive.`in`.ar

import java.io.File

/**
 * A slow, simple renderer for the JVM tests: it draws what an effect asks for on a picture, with the same lighting maths as the phone's GL shaders (ArShaders.MESH_FRAGMENT).
 * It exists so an effect can be SEEN (build/ar-previews) without a phone. Run from the module folder (android/app): the assets are read from src/main/assets/ar.
 */
class SoftwareCanvas(override val width: Float, override val height: Float, background: Pixmap? = null) : ArCanvas {
    private val w = width.toInt()
    private val h = height.toInt()
    private val rgb = FloatArray(w * h * 3)
    private val depth = FloatArray(w * h) { Float.MAX_VALUE }
    private val assets = File("src/main/assets/ar")

    init {
        for (y in 0 until h) for (x in 0 until w) {
            val c = if (background != null) background.get(x * background.width / w, y * background.height / h) else 0xFF70747C.toInt()
            rgb[(y * w + x) * 3] = ((c shr 16) and 255) / 255f
            rgb[(y * w + x) * 3 + 1] = ((c shr 8) and 255) / 255f
            rgb[(y * w + x) * 3 + 2] = (c and 255) / 255f
        }
    }

    /** premultiplied RGBA floats */
    private class Img(val w: Int, val h: Int, val data: FloatArray) {
        fun sample(s: Float, t: Float, out: FloatArray) {
            val x = s * w - 0.5f
            val y = t * h - 0.5f
            val x0 = Math.floor(x.toDouble()).toInt()
            val y0 = Math.floor(y.toDouble()).toInt()
            val fx = x - x0
            val fy = y - y0
            for (c in 0..3) out[c] = 0f
            for (j in 0..1) for (i in 0..1) {
                val xx = (x0 + i).coerceIn(0, w - 1)
                val yy = (y0 + j).coerceIn(0, h - 1)
                val k = (if (i == 0) 1 - fx else fx) * (if (j == 0) 1 - fy else fy)
                for (c in 0..3) out[c] += data[(yy * w + xx) * 4 + c] * k
            }
        }
    }

    private fun load(file: File): Img? {
        if (!file.exists()) return null
        val im = Png.read(file)
        val d = FloatArray(im.width * im.height * 4)
        for (y in 0 until im.height) for (x in 0 until im.width) {
            val c = im.get(x, y)
            val a = ((c ushr 24) and 255) / 255f
            val i = (y * im.width + x) * 4
            d[i] = ((c shr 16) and 255) / 255f * a
            d[i + 1] = ((c shr 8) and 255) / 255f * a
            d[i + 2] = (c and 255) / 255f * a
            d[i + 3] = a
        }
        return Img(im.width, im.height, d)
    }

    private val sprites = HashMap<ArSprite, Img?>()
    private val models = HashMap<ArModel, Pair<MeshData, Img?>>()

    override fun sprite(sprite: ArSprite, cx: Float, cy: Float, w: Float, h: Float, rotation: Float, alpha: Float, tint: Tint, additive: Boolean, depth: Float) {
        if (alpha <= 0.002f || w <= 0.5f || h <= 0.5f) return
        val img = sprites.getOrPut(sprite) { load(File(assets, "sprites/${sprite.asset}.png")) } ?: return
        val c = Math.cos(rotation.toDouble()).toFloat()
        val s = Math.sin(rotation.toDouble()).toFloat()
        val r = Math.hypot(w.toDouble(), h.toDouble()).toFloat() / 2f
        val x0 = Math.max(0, (cx - r).toInt()); val x1 = Math.min(this.w - 1, (cx + r).toInt() + 1)
        val y0 = Math.max(0, (cy - r).toInt()); val y1 = Math.min(this.h - 1, (cy + r).toInt() + 1)
        val px = FloatArray(4)
        for (y in y0..y1) for (x in x0..x1) {
            val dx = x + 0.5f - cx
            val dy = y + 0.5f - cy
            val u = dx * c + dy * s
            val v = -dx * s + dy * c
            val ts = u / w + 0.5f
            val tt = v / h + 0.5f
            if (ts < 0f || ts > 1f || tt < 0f || tt > 1f) continue
            img.sample(ts, tt, px)
            val a = px[3] * alpha
            if (a <= 0.001f) continue
            if (depth != ArCanvas.NEAR && depth / width >= this.depth[y * this.w + x]) continue   // behind the head or a model
            val i = (y * this.w + x) * 3
            val sr = px[0] * tint.r * alpha
            val sg = px[1] * tint.g * alpha
            val sb = px[2] * tint.b * alpha
            if (additive) {
                rgb[i] = Math.min(1f, rgb[i] + sr); rgb[i + 1] = Math.min(1f, rgb[i + 1] + sg); rgb[i + 2] = Math.min(1f, rgb[i + 2] + sb)
            } else {
                rgb[i] = sr + rgb[i] * (1 - a); rgb[i + 1] = sg + rgb[i + 1] * (1 - a); rgb[i + 2] = sb + rgb[i + 2] * (1 - a)
            }
        }
    }

    private val sphere = ArHead.sphere()

    override fun occluder(matrix: FloatArray) = drawMesh(sphere, null, matrix, MeshStyle(), depthOnly = true)

    override fun mesh(model: ArModel, matrix: FloatArray, style: MeshStyle) {
        val (mesh, tex) = models.getOrPut(model) {
            val m = MeshData.parse(File(assets, "meshes/${model.asset}.bin").readBytes())
            Pair(m, model.texture?.let { load(File(assets, "meshes/$it.png")) })
        }
        drawMesh(mesh, tex, matrix, style, depthOnly = false)
    }

    private fun drawMesh(mesh: MeshData, tex: Img?, matrix: FloatArray, style: MeshStyle, depthOnly: Boolean) {
        val proj = Mat4.overlayProjection(width, height)
        val n = mesh.vertexCount
        val sx = FloatArray(n); val sy = FloatArray(n); val sz = FloatArray(n)
        val nx = FloatArray(n); val ny = FloatArray(n); val nz = FloatArray(n)
        for (i in 0 until n) {
            val p = mesh.positionAt(i, style.morph)
            val wx = matrix[0] * p.x + matrix[4] * p.y + matrix[8] * p.z + matrix[12]
            val wy = matrix[1] * p.x + matrix[5] * p.y + matrix[9] * p.z + matrix[13]
            val wz = matrix[2] * p.x + matrix[6] * p.y + matrix[10] * p.z + matrix[14]
            val cx = proj[0] * wx + proj[12]
            val cy = proj[5] * wy + proj[13]
            sx[i] = (cx + 1f) / 2f * width
            sy[i] = (1f - cy) / 2f * height
            sz[i] = proj[10] * wz
            val ax = mesh.normals[i * 3]; val ay = mesh.normals[i * 3 + 1]; val az = mesh.normals[i * 3 + 2]
            val tx = matrix[0] * ax + matrix[4] * ay + matrix[8] * az
            val ty = matrix[1] * ax + matrix[5] * ay + matrix[9] * az
            val tz = matrix[2] * ax + matrix[6] * ay + matrix[10] * az
            val l = Math.sqrt((tx * tx + ty * ty + tz * tz).toDouble()).toFloat().coerceAtLeast(1e-9f)
            nx[i] = tx / l; ny[i] = ty / l; nz[i] = tz / l
        }
        val uv = mesh.uvs
        val px = FloatArray(4)
        for (t in 0 until mesh.triangleCount) {
            val a = mesh.indices[t * 3].toInt() and 0xFFFF
            val b = mesh.indices[t * 3 + 1].toInt() and 0xFFFF
            val c = mesh.indices[t * 3 + 2].toInt() and 0xFFFF
            val minX = Math.max(0, Math.floor(minOf(sx[a], sx[b], sx[c]).toDouble()).toInt())
            val maxX = Math.min(w - 1, Math.ceil(maxOf(sx[a], sx[b], sx[c]).toDouble()).toInt())
            val minY = Math.max(0, Math.floor(minOf(sy[a], sy[b], sy[c]).toDouble()).toInt())
            val maxY = Math.min(h - 1, Math.ceil(maxOf(sy[a], sy[b], sy[c]).toDouble()).toInt())
            val den = (sy[b] - sy[c]) * (sx[a] - sx[c]) + (sx[c] - sx[b]) * (sy[a] - sy[c])
            if (Math.abs(den) < 1e-9f) continue
            for (y in minY..maxY) for (x in minX..maxX) {
                val fx = x + 0.5f; val fy = y + 0.5f
                val l1 = ((sy[b] - sy[c]) * (fx - sx[c]) + (sx[c] - sx[b]) * (fy - sy[c])) / den
                val l2 = ((sy[c] - sy[a]) * (fx - sx[c]) + (sx[a] - sx[c]) * (fy - sy[c])) / den
                val l3 = 1f - l1 - l2
                if (l1 < -0.0005f || l2 < -0.0005f || l3 < -0.0005f) continue
                val z = l1 * sz[a] + l2 * sz[b] + l3 * sz[c]
                val di = y * w + x
                if (z >= depth[di]) continue
                var n0 = l1 * nx[a] + l2 * nx[b] + l3 * nx[c]
                var n1 = l1 * ny[a] + l2 * ny[b] + l3 * ny[c]
                var n2 = l1 * nz[a] + l2 * nz[b] + l3 * nz[c]
                val nl = Math.sqrt((n0 * n0 + n1 * n1 + n2 * n2).toDouble()).toFloat().coerceAtLeast(1e-9f)
                n0 /= nl; n1 /= nl; n2 /= nl
                if (depthOnly) { depth[di] = z; continue }
                var br = style.r; var bg = style.g; var bb = style.b
                if (tex != null && uv != null) {
                    val u = l1 * uv[a * 2] + l2 * uv[b * 2] + l3 * uv[c * 2]
                    val v = l1 * uv[a * 2 + 1] + l2 * uv[b * 2 + 1] + l3 * uv[c * 2 + 1]
                    tex.sample(u, 1f - v, px)
                    val ia = if (px[3] > 1e-4f) 1f / px[3] else 0f
                    val f = style.flatten
                    br = br * px[0] * ia * (1 - f) + style.r * f
                    bg = bg * px[1] * ia * (1 - f) + style.g * f
                    bb = bb * px[2] * ia * (1 - f) + style.b * f
                }
                val shaded = ArShading.shade(n0, n1, n2, br, bg, bb, style.specular, style.shininess)
                val i = di * 3
                depth[di] = z
                val al = style.alpha
                rgb[i] = shaded[0] * al + rgb[i] * (1 - al)
                rgb[i + 1] = shaded[1] * al + rgb[i + 1] * (1 - al)
                rgb[i + 2] = shaded[2] * al + rgb[i + 2] * (1 - al)
            }
        }
    }

    fun toImage(): Pixmap {
        val im = Pixmap(w, h)
        for (y in 0 until h) for (x in 0 until w) {
            val i = (y * w + x) * 3
            val r = (rgb[i].coerceIn(0f, 1f) * 255).toInt()
            val g = (rgb[i + 1].coerceIn(0f, 1f) * 255).toInt()
            val b = (rgb[i + 2].coerceIn(0f, 1f) * 255).toInt()
            im.set(x, y, (255 shl 24) or (r shl 16) or (g shl 8) or b)
        }
        return im
    }
}
