package com.sabalive.`in`.ar

import java.io.File
import org.junit.Assume.assumeTrue
import org.junit.Test

/**
 * The look of every filter on REAL faces: it reads photos and their MediaPipe landmarks from build/ar-board (photoN.png + photoN.json: {width, height, landmarks [[x,y,z]...],
 * blendshapes {name: score}}; made with MediaPipe's own JavaScript build, see tool/ar_assets/README.md) and draws the 12 filters with the same effect code the phone runs.
 * Skipped when the files are not there. The photos are people's faces: they stay in build/ (never committed).
 */
class ArBoardTest {
    private val dir = File("build/ar-board")

    private fun numbers(json: String): FloatArray {
        val key = json.indexOf("\"landmarks\"")
        val open = json.indexOf('[', key)
        // find the matching close of the outer array
        var depth = 0; var end = open
        for (i in open until json.length) { if (json[i] == '[') depth++ else if (json[i] == ']') { depth--; if (depth == 0) { end = i; break } } }
        val nums = Regex("-?[0-9]+\\.?[0-9]*(?:[eE][-+]?[0-9]+)?").findAll(json.substring(open, end)).map { it.value.toFloat() }.toList()
        return nums.toFloatArray()
    }

    private fun blend(json: String, name: String): Float {
        val m = Regex("\"$name\"\\s*:\\s*(-?[0-9.eE-]+)").find(json) ?: return 0f
        return m.groupValues[1].toFloat()
    }

    private fun scaled(src: Pixmap, w: Int, h: Int): Pixmap {
        val out = Pixmap(w, h)
        for (y in 0 until h) for (x in 0 until w) out.set(x, y, src.get(x * src.width / w, y * src.height / h))
        return out
    }

    private fun board(name: String, tileW: Int) {
        val png = File(dir, "$name.png"); val js = File(dir, "$name.json")
        assumeTrue("no $name in build/ar-board", png.exists() && js.exists())
        val photo = Png.read(png)
        val json = js.readText()
        val lm = numbers(json)
        val tileH = Math.round(tileW * photo.height / photo.width.toFloat())
        val bg = scaled(photo, tileW, tileH)
        val tiles = ArrayList<Pixmap>()
        for (id in ArEffects.ids) {
            val smile = (blend(json, "mouthSmileLeft") + blend(json, "mouthSmileRight")) / 2f
            // the expression filters are shown in the state that makes them appear
            val expr = when (id) {
                "heart_eyes" -> Expression(smile = Math.max(smile, 0.85f))
                "kiss_hearts" -> Expression(pucker = 0.85f)
                "sparkle_cheeks" -> Expression(smile = Math.max(smile, 0.7f), jawOpen = 0.5f)
                else -> Expression(smile = smile, jawOpen = blend(json, "jawOpen"))
            }
            val face = FaceGeometry.fromLandmarks(lm, tileW.toFloat(), tileH.toFloat(), expr)!!
            val canvas = SoftwareCanvas(tileW.toFloat(), tileH.toFloat(), bg)
            val fx = ArEffects.create(id)!!
            val scratch = RecordingCanvas(tileW.toFloat(), tileH.toFloat())
            val frames = 52
            for (i in 0 until frames - 1) fx.render(scratch, face, i / 30f, 1f / 30f)
            fx.render(canvas, face, (frames - 1) / 30f, 1f / 30f)
            tiles.add(canvas.toImage())
        }
        val cols = 4; val rows = 3
        val sheet = Pixmap(tileW * cols, tileH * rows)
        for ((i, t) in tiles.withIndex()) {
            val ox = (i % cols) * tileW; val oy = (i / cols) * tileH
            for (y in 0 until tileH) for (x in 0 until tileW) sheet.set(ox + x, oy + y, t.get(x, y))
        }
        Png.write(File("build/ar-previews/board_$name.png"), sheet)
        for ((i, id) in ArEffects.ids.withIndex()) Png.write(File("build/ar-previews/board_${name}_$id.png"), tiles[i])
    }

    /** The face mask on a real face: green = smoothing may act, blue = only tone may change; the eyes, brows and lips are cut out of the green. */
    private fun maskPicture(name: String, tileW: Int) {
        val png = File(dir, "$name.png"); val js = File(dir, "$name.json")
        assumeTrue("no $name in build/ar-board", png.exists() && js.exists())
        val photo = Png.read(png)
        val lm = numbers(js.readText())
        val tileH = Math.round(tileW * photo.height / photo.width.toFloat())
        val bg = scaled(photo, tileW, tileH)
        val shape = FaceMaskGeometry.build(lm, tileW.toFloat() / tileH)!!
        val out = Pixmap(tileW * 2, tileH)
        for (y in 0 until tileH) for (x in 0 until tileW) {
            val c = bg.get(x, y)
            out.set(x, y, c)
            var r = (c shr 16) and 255; var g = (c shr 8) and 255; var b = c and 255
            val nx = (x + 0.5f) / tileW; val ny = (y + 0.5f) / tileH
            if (shape.smoothsAt(nx, ny)) { g = (g * 0.45f + 255 * 0.55f).toInt(); r = (r * 0.6f).toInt(); b = (b * 0.6f).toInt() }
            else if (shape.tonesAt(nx, ny)) { b = (b * 0.5f + 255 * 0.5f).toInt(); r = (r * 0.7f).toInt() }
            out.set(tileW + x, y, (255 shl 24) or (r shl 16) or (g shl 8) or b)
        }
        Png.write(File("build/ar-previews/mask_$name.png"), out)
    }

    @Test fun mask1() = maskPicture("photo1", 360)

    @Test fun mask2() = maskPicture("photo2", 360)

    @Test fun photo1() = board("photo1", 360)

    @Test fun photo2() = board("photo2", 360)
}
