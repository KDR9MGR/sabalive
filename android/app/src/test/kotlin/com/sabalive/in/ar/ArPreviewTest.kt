package com.sabalive.`in`.ar

import java.io.File
import org.junit.Test

/**
 * Draws every filter with the software renderer on a made-up face and writes the pictures to build/ar-previews (a contact sheet and one file per filter). It asserts
 * only that something was drawn: it is there to be LOOKED at (the real photos come from the board test with MediaPipe landmarks, see tool/ar_assets/README.md).
 */
class ArPreviewTest {
    private val outDir = File("build/ar-previews")

    /** A stand-in head: a skin-coloured oval with dark eyes and a mouth, so the place of an effect can be judged. */
    private fun background(f: FaceFrame, w: Int, h: Int): Pixmap {
        val bg = Pixmap(w, h)
        for (y in 0 until h) for (x in 0 until w) {
            val g = 0x5A + (y * 40 / h)
            bg.set(x, y, (255 shl 24) or (g shl 16) or ((g + 6) shl 8) or (g + 14))
        }
        fun blob(cx: Float, cy: Float, rx: Float, ry: Float, rgb: Int, rot: Float = 0f) {
            val c = Math.cos(rot.toDouble()); val s = Math.sin(rot.toDouble())
            for (y in Math.max(0, (cy - ry * 1.5f).toInt())..Math.min(h - 1, (cy + ry * 1.5f).toInt())) for (x in Math.max(0, (cx - rx * 1.5f).toInt())..Math.min(w - 1, (cx + rx * 1.5f).toInt())) {
                val dx = x - cx; val dy = y - cy
                val u = (dx * c + dy * s) / rx; val v = (-dx * s + dy * c) / ry
                if (u * u + v * v <= 1.0) bg.set(x, y, (255 shl 24) or rgb)
            }
        }
        val c = f.center
        blob(c.x, c.y + f.faceH * 0.02f, f.faceW * 0.5f, f.faceH * 0.56f, 0xD8A58A, f.roll)
        blob(f.eyeL.x, f.eyeL.y, f.faceW * 0.07f, f.faceW * 0.035f, 0x3A2A24, f.roll)
        blob(f.eyeR.x, f.eyeR.y, f.faceW * 0.07f, f.faceW * 0.035f, 0x3A2A24, f.roll)
        blob(f.mouth.x, f.mouth.y, f.faceW * 0.13f, f.faceW * 0.03f, 0x9A3F4A, f.roll)
        blob(f.nose.x, f.nose.y + f.faceH * 0.02f, f.faceW * 0.05f, f.faceW * 0.035f, 0xC48E74, f.roll)
        return bg
    }

    private fun faceFor(id: String, w: Int, h: Int, yaw: Float, roll: Float): FaceFrame {
        val expr = when (id) {
            "heart_eyes" -> Expression(smile = 0.85f)
            "kiss_hearts" -> Expression(pucker = 0.85f)
            "sparkle_cheeks" -> Expression(smile = 0.7f, jawOpen = 0.45f)
            else -> Expression()
        }
        return FaceGeometry.fromLandmarks(SyntheticFace.landmarks(yaw, 0f, roll, w.toFloat(), h.toFloat(), 0.46f, 0.5f, 0.42f), w.toFloat(), h.toFloat(), expr)!!
    }

    private fun render(id: String, yaw: Float, roll: Float, seconds: Float): Pixmap {
        val w = 360; val h = 640
        val f = faceFor(id, w, h, yaw, roll)
        val c = SoftwareCanvas(w.toFloat(), h.toFloat(), background(f, w, h))
        val fx = ArEffects.create(id)!!
        // run the filter up to the moment, drawing only the last frame
        val frames = (seconds * 30).toInt()
        val scratch = RecordingCanvas(w.toFloat(), h.toFloat())
        for (i in 0 until frames - 1) fx.render(scratch, f, i / 30f, 1f / 30f)
        fx.render(c, f, (frames - 1) / 30f, 1f / 30f)
        return c.toImage()
    }

    private fun sheet(pics: List<Pixmap>, cols: Int): Pixmap {
        val tw = pics[0].width; val th = pics[0].height
        val rows = (pics.size + cols - 1) / cols
        val out = Pixmap(tw * cols, th * rows)
        for ((i, p) in pics.withIndex()) {
            val ox = (i % cols) * tw; val oy = (i / cols) * th
            for (y in 0 until th) for (x in 0 until tw) out.set(ox + x, oy + y, p.get(x, y))
        }
        return out
    }

    @Test fun contactSheetOfAllTwelve() {
        val pics = ArEffects.ids.map { id -> render(id, 0f, 0f, 1.6f).also { Png.write(File(outDir, "$id.png"), it) } }
        Png.write(File(outDir, "sheet_front.png"), sheet(pics, 4))
        val turned = ArEffects.ids.map { id -> render(id, 0.55f, 0.25f, 1.6f) }
        Png.write(File(outDir, "sheet_turned.png"), sheet(turned, 4))
        check(outDir.listFiles()!!.size >= 14)
    }
}
