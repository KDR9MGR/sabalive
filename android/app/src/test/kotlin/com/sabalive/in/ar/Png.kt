package com.sabalive.`in`.ar

import java.io.ByteArrayOutputStream
import java.io.File
import java.nio.ByteBuffer
import java.util.zip.CRC32
import java.util.zip.Deflater
import java.util.zip.Inflater

/** ARGB pixels (alpha in the top byte), row 0 at the top. */
class Pixmap(val width: Int, val height: Int, val argb: IntArray = IntArray(width * height)) {
    fun get(x: Int, y: Int): Int = argb[y * width + x]
    fun set(x: Int, y: Int, c: Int) { argb[y * width + x] = c }
}

/** A tiny PNG reader (8-bit, not interlaced: grey, grey+alpha, RGB, RGBA, palette) and writer (RGB), because the JVM unit-test classpath of an Android module has no ImageIO. */
object Png {
    fun read(file: File): Pixmap = decode(file.readBytes())

    fun decode(data: ByteArray): Pixmap {
        val b = ByteBuffer.wrap(data)
        require(data.size > 33 && b.long == 0x89504E470D0A1A0AUL.toLong()) { "not a png" }
        var w = 0; var h = 0; var depth = 0; var ctype = 0; var interlace = 0
        var palette: ByteArray? = null
        var trns: ByteArray? = null
        val idat = ByteArrayOutputStream()
        while (b.remaining() >= 12) {
            val len = b.int
            val type = ByteArray(4).also { b.get(it) }.toString(Charsets.US_ASCII)
            val body = ByteArray(len).also { b.get(it) }
            b.int // crc
            when (type) {
                "IHDR" -> {
                    val c = ByteBuffer.wrap(body)
                    w = c.int; h = c.int; depth = c.get().toInt(); ctype = c.get().toInt(); c.get(); c.get(); interlace = c.get().toInt()
                }
                "PLTE" -> palette = body
                "tRNS" -> trns = body
                "IDAT" -> idat.write(body)
                "IEND" -> break
            }
        }
        require(depth == 8 && interlace == 0) { "png depth $depth interlace $interlace not supported" }
        val channels = when (ctype) { 0 -> 1; 2 -> 3; 3 -> 1; 4 -> 2; 6 -> 4; else -> error("png colour type $ctype") }
        val stride = w * channels
        val raw = ByteArray((stride + 1) * h)
        val inf = Inflater()
        inf.setInput(idat.toByteArray())
        var off = 0
        while (off < raw.size && !inf.finished()) { val n = inf.inflate(raw, off, raw.size - off); if (n == 0 && inf.needsInput()) break; off += n }
        inf.end()
        val px = ByteArray(stride * h)
        for (y in 0 until h) {
            val f = raw[y * (stride + 1)].toInt()
            for (x in 0 until stride) {
                val cur = raw[y * (stride + 1) + 1 + x].toInt() and 255
                val left = if (x >= channels) px[y * stride + x - channels].toInt() and 255 else 0
                val up = if (y > 0) px[(y - 1) * stride + x].toInt() and 255 else 0
                val ul = if (y > 0 && x >= channels) px[(y - 1) * stride + x - channels].toInt() and 255 else 0
                val v = when (f) {
                    0 -> cur
                    1 -> cur + left
                    2 -> cur + up
                    3 -> cur + ((left + up) shr 1)
                    4 -> { val p = left + up - ul; val pa = Math.abs(p - left); val pb = Math.abs(p - up); val pc = Math.abs(p - ul); cur + (if (pa <= pb && pa <= pc) left else if (pb <= pc) up else ul) }
                    else -> error("png filter $f")
                }
                px[y * stride + x] = v.toByte()
            }
        }
        val out = Pixmap(w, h)
        for (y in 0 until h) for (x in 0 until w) {
            val i = y * stride + x * channels
            fun p(k: Int) = px[i + k].toInt() and 255
            val argb = when (ctype) {
                0 -> { val g = p(0); (255 shl 24) or (g shl 16) or (g shl 8) or g }
                2 -> (255 shl 24) or (p(0) shl 16) or (p(1) shl 8) or p(2)
                3 -> { val k = p(0) * 3; val pl = palette!!; val a = if (trns != null && p(0) < trns.size) trns[p(0)].toInt() and 255 else 255
                    (a shl 24) or ((pl[k].toInt() and 255) shl 16) or ((pl[k + 1].toInt() and 255) shl 8) or (pl[k + 2].toInt() and 255) }
                4 -> { val g = p(0); (p(1) shl 24) or (g shl 16) or (g shl 8) or g }
                else -> (p(3) shl 24) or (p(0) shl 16) or (p(1) shl 8) or p(2)
            }
            out.set(x, y, argb)
        }
        return out
    }

    fun write(file: File, image: Pixmap) {
        val raw = ByteArrayOutputStream()
        for (y in 0 until image.height) {
            raw.write(0)
            for (x in 0 until image.width) {
                val c = image.get(x, y)
                raw.write((c shr 16) and 255); raw.write((c shr 8) and 255); raw.write(c and 255)
            }
        }
        val def = Deflater(6)
        def.setInput(raw.toByteArray()); def.finish()
        val z = ByteArrayOutputStream()
        val buf = ByteArray(65536)
        while (!def.finished()) z.write(buf, 0, def.deflate(buf))
        def.end()
        val out = ByteArrayOutputStream()
        out.write(byteArrayOf(0x89.toByte(), 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A))
        fun chunk(type: String, body: ByteArray) {
            out.write(ByteBuffer.allocate(4).putInt(body.size).array())
            val t = type.toByteArray(Charsets.US_ASCII)
            out.write(t); out.write(body)
            val crc = CRC32(); crc.update(t); crc.update(body)
            out.write(ByteBuffer.allocate(4).putInt(crc.value.toInt()).array())
        }
        chunk("IHDR", ByteBuffer.allocate(13).putInt(image.width).putInt(image.height).put(8).put(2).put(0).put(0).put(0).array())
        chunk("IDAT", z.toByteArray())
        chunk("IEND", ByteArray(0))
        file.parentFile?.mkdirs()
        file.writeBytes(out.toByteArray())
    }
}
