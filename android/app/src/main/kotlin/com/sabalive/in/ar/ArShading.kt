package com.sabalive.`in`.ar

/**
 * The lighting of the 3D filters, in plain Kotlin. The GLSL in [ArShaders.MESH_FRAGMENT] is the same maths line for line; the JVM tests' software renderer calls this one,
 * so what the previews show is what the phone draws.
 *
 * World: x right, y down, z away from the camera. The key light sits up, left and in front of the face; the viewer looks along +z.
 */
object ArShading {
    private const val LX = -0.45f
    private const val LY = -0.60f
    private const val LZ = -0.65f
    private val LL = Math.sqrt((LX * LX + LY * LY + LZ * LZ).toDouble()).toFloat()
    val LIGHT = floatArrayOf(LX / LL, LY / LL, LZ / LL)

    /** Toward the camera. */
    val VIEW = floatArrayOf(0f, 0f, -1f)

    const val AMBIENT = 0.38f
    const val DIFFUSE = 0.62f
    const val RIM = 0.18f

    /** [n] is a world normal (any length); returns the lit colour, not yet clamped. */
    fun shade(nx0: Float, ny0: Float, nz0: Float, r: Float, g: Float, b: Float, specular: Float, shininess: Float): FloatArray {
        var nx = nx0; var ny = ny0; var nz = nz0
        val l = Math.sqrt((nx * nx + ny * ny + nz * nz).toDouble()).toFloat()
        if (l > 1e-9f) { nx /= l; ny /= l; nz /= l }
        // a surface seen from behind is lit as seen from the front (thin open shells like the crown's inside)
        if (nx * VIEW[0] + ny * VIEW[1] + nz * VIEW[2] < 0f) { nx = -nx; ny = -ny; nz = -nz }
        val nl = Math.max(nx * LIGHT[0] + ny * LIGHT[1] + nz * LIGHT[2], 0f)
        var hx = LIGHT[0] + VIEW[0]; var hy = LIGHT[1] + VIEW[1]; var hz = LIGHT[2] + VIEW[2]
        val hl = Math.sqrt((hx * hx + hy * hy + hz * hz).toDouble()).toFloat()
        hx /= hl; hy /= hl; hz /= hl
        val nh = Math.max(nx * hx + ny * hy + nz * hz, 0f)
        val sp = Math.pow(nh.toDouble(), shininess.toDouble()).toFloat() * specular
        val nv = Math.max(nx * VIEW[0] + ny * VIEW[1] + nz * VIEW[2], 0f)
        val rim = Math.pow((1f - nv).toDouble(), 3.0).toFloat() * RIM
        val k = AMBIENT + DIFFUSE * nl
        return floatArrayOf(r * (k + rim) + sp, g * (k + rim) + sp, b * (k + rim) + sp)
    }
}
