package com.sabalive.`in`.ar

import java.io.File
import org.junit.Test

/** Each 3D model alone, big, from the front, tilted and turned, so its shape, lighting and texture can be judged (build/ar-previews/models.png). */
class ArModelsPreviewTest {
    private fun tile(model: ArModel, tilt: Float, turn: Float, style: MeshStyle, scale: Float, y: Float = 0f): Pixmap {
        val c = SoftwareCanvas(300f, 300f)
        val ex = Vec3(1f, 0f, 0f); val ey = Vec3(0f, 1f, 0f); val ez = Vec3(0f, 0f, 1f)
        val base = Mat4.onFace(Vec3(150f, 150f + y, 0f), ex, ey, ez, scale)
        val m = Mat4.mul(base, Mat4.mul(Mat4.rotationY(turn), Mat4.rotationX(tilt)))
        c.mesh(model, m, style)
        return c.toImage()
    }

    @Test fun models() {
        val gold = MeshStyle(0.93f, 0.72f, 0.36f, specular = 0.9f, shininess = 38f, flatten = 0.55f)
        val rose = MeshStyle(0.96f, 0.64f, 0.54f, specular = 1f, shininess = 60f)
        val tiles = listOf(
            tile(ArModel.CROWN, 0f, 0f, gold, 220f),
            tile(ArModel.CROWN, -0.26f, 0f, gold, 220f),
            tile(ArModel.CROWN, 0.5f, 0.6f, gold, 220f),
            tile(ArModel.CROWN, 0f, 0f, MeshStyle(), 220f),
            tile(ArModel.GLASSES_FRAME, 0f, 0f, rose, 250f),
            tile(ArModel.GLASSES_FRAME, 0f, 0.7f, rose, 250f),
            tile(ArModel.BUTTERFLY, 0f, 0f, MeshStyle(specular = 0.12f, shininess = 12f), 250f),
            tile(ArModel.BUTTERFLY, 0f, 0f, MeshStyle(specular = 0.12f, shininess = 12f, morph = 0.6f), 250f),
        )
        val sheet = Pixmap(300 * 4, 300 * 2)
        for ((i, t) in tiles.withIndex()) for (y in 0 until 300) for (x in 0 until 300) sheet.set((i % 4) * 300 + x, (i / 4) * 300 + y, t.get(x, y))
        Png.write(File("build/ar-previews/models.png"), sheet)
    }
}
