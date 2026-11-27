package com.sabalive.`in`.ar

/** The invisible head the filters hide things behind: a unit sphere stretched to the size of the person's head and turned with it. */
object ArHead {
    /** A unit sphere (normals = positions), [lat] bands, [lon] slices. */
    fun sphere(lat: Int = 10, lon: Int = 16): MeshData {
        val n = (lat + 1) * (lon + 1)
        val pos = FloatArray(n * 3)
        var k = 0
        for (i in 0..lat) {
            val th = Math.PI * i / lat
            for (j in 0..lon) {
                val ph = 2.0 * Math.PI * j / lon
                pos[k++] = (Math.sin(th) * Math.cos(ph)).toFloat()
                pos[k++] = Math.cos(th).toFloat()
                pos[k++] = (Math.sin(th) * Math.sin(ph)).toFloat()
            }
        }
        val idx = ShortArray(lat * lon * 6)
        var m = 0
        for (i in 0 until lat) for (j in 0 until lon) {
            val a = i * (lon + 1) + j
            val b = a + lon + 1
            idx[m++] = a.toShort(); idx[m++] = b.toShort(); idx[m++] = (a + 1).toShort()
            idx[m++] = (a + 1).toShort(); idx[m++] = b.toShort(); idx[m++] = (b + 1).toShort()
        }
        return MeshData(pos, pos.copyOf(), null, null, idx, Vec3(-1f, -1f, -1f), Vec3(1f, 1f, 1f))
    }

    /** The head as an ellipsoid: ear to ear wide, chin to the top of the skull tall, about as deep as it is wide, its front at the eyes. */
    fun matrix(f: FaceFrame): FloatArray {
        val rx = f.faceW * 0.50f
        val ry = f.faceH * 0.69f
        val rz = f.faceW * 0.52f
        val skullTop = f.forehead + f.up * (f.faceH * 0.38f)
        val mid = Vec3.mix(f.chin, skullTop, 0.5f)
        // the front of the ellipsoid passes through the eyes; the middle is that far behind them, along the head's own back
        val eye = f.eyeMid
        val centre = Vec3(mid.x, mid.y, eye.z) + f.ez * rz
        val m = Mat4.identity()
        m[0] = f.ex.x * rx; m[1] = f.ex.y * rx; m[2] = f.ex.z * rx
        m[4] = f.ey.x * ry; m[5] = f.ey.y * ry; m[6] = f.ey.z * ry
        m[8] = f.ez.x * rz; m[9] = f.ez.y * rz; m[10] = f.ez.z * rz
        m[12] = centre.x; m[13] = centre.y; m[14] = centre.z
        return m
    }
}
