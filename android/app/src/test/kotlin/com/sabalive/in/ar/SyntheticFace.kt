package com.sabalive.`in`.ar

/**
 * A made-up face seen from any angle, as MediaPipe would report it: the landmarks the filters use are put on a simple 3D model (unit = one face width, y down, z toward
 * the back of the head), turned by yaw (to the picture's right = positive), pitch (up = positive) and roll (clockwise = positive), and projected flat.
 */
object SyntheticFace {
    private val model: Map<Int, FloatArray> = buildModel()

    private fun buildModel(): Map<Int, FloatArray> {
        val m = HashMap<Int, FloatArray>(mapOf(
        Lm.FACE_EDGE_A to floatArrayOf(-0.5f, 0.05f, 0.05f), Lm.FACE_EDGE_B to floatArrayOf(0.5f, 0.05f, 0.05f),
        Lm.FOREHEAD to floatArrayOf(0f, -0.62f, 0.0f), Lm.CHIN to floatArrayOf(0f, 0.63f, 0.02f),
        Lm.NOSE to floatArrayOf(0f, 0.05f, -0.25f),
        Lm.IRIS_A to floatArrayOf(-0.2f, -0.10f, -0.05f), Lm.IRIS_B to floatArrayOf(0.2f, -0.10f, -0.05f),
        Lm.EYE_A_OUTER to floatArrayOf(-0.27f, -0.10f, -0.02f), Lm.EYE_A_INNER to floatArrayOf(-0.12f, -0.10f, -0.05f),
        Lm.EYE_B_INNER to floatArrayOf(0.12f, -0.10f, -0.05f), Lm.EYE_B_OUTER to floatArrayOf(0.27f, -0.10f, -0.02f),
        Lm.LIP_TOP to floatArrayOf(0f, 0.30f, -0.10f), Lm.LIP_BOTTOM to floatArrayOf(0f, 0.33f, -0.10f),
        Lm.CHEEK_A to floatArrayOf(-0.36f, 0.12f, -0.02f), Lm.CHEEK_B to floatArrayOf(0.36f, 0.12f, -0.02f),
        Lm.TEMPLE_A to floatArrayOf(-0.47f, -0.30f, 0.05f), Lm.TEMPLE_B to floatArrayOf(0.47f, -0.30f, 0.05f),
        ))
        // the outlines the face mask is cut from (FaceMaskGeometry): the face outline, eyes, brows and lips, as rings on simple ellipses
        fun ring(idx: IntArray, cx: Float, cy: Float, rx: Float, ry: Float, z: Float, startDeg: Float = 0f) {
            for ((n, i) in idx.withIndex()) {
                val a = Math.toRadians((startDeg + 360.0 * n / idx.size))
                m.putIfAbsent(i, floatArrayOf(cx + rx * Math.cos(a).toFloat(), cy + ry * Math.sin(a).toFloat(), z))
            }
        }
        ring(FaceMaskGeometry.OVAL, 0f, 0.005f, 0.5f, 0.625f, 0.04f, -90f)
        ring(FaceMaskGeometry.EYE_A, -0.2f, -0.10f, 0.07f, 0.03f, -0.05f)
        ring(FaceMaskGeometry.EYE_B, 0.2f, -0.10f, 0.07f, 0.03f, -0.05f)
        ring(FaceMaskGeometry.BROW_A, -0.2f, -0.185f, 0.10f, 0.015f, -0.04f)
        ring(FaceMaskGeometry.BROW_B, 0.2f, -0.185f, 0.10f, 0.015f, -0.04f)
        ring(FaceMaskGeometry.LIPS, 0f, 0.315f, 0.13f, 0.04f, -0.10f)
        return m
    }

    /** 478 landmarks (x, y, z each) of the face in a [width] x [height] picture, [faceWidth] of the picture's width wide, its middle at ([cx], [cy]) (0..1). */
    fun landmarks(
        yaw: Float = 0f, pitch: Float = 0f, roll: Float = 0f, width: Float = 720f, height: Float = 1280f,
        faceWidth: Float = 0.45f, cx: Float = 0.5f, cy: Float = 0.40f,
    ): FloatArray {
        val out = FloatArray(478 * 3)
        val phi = -yaw          // about the vertical axis
        val theta = -pitch      // about the horizontal axis
        val cp = Math.cos(phi.toDouble()).toFloat(); val sp = Math.sin(phi.toDouble()).toFloat()
        val ct = Math.cos(theta.toDouble()).toFloat(); val st = Math.sin(theta.toDouble()).toFloat()
        val cr = Math.cos(roll.toDouble()).toFloat(); val sr = Math.sin(roll.toDouble()).toFloat()
        for ((idx, p) in model) {
            var x = p[0]; var y = p[1]; var z = p[2]
            // yaw: about y
            val x1 = x * cp + z * sp; val z1 = -x * sp + z * cp
            x = x1; z = z1
            // pitch: about x
            val y2 = y * ct - z * st; val z2 = y * st + z * ct
            y = y2; z = z2
            // roll: in the picture plane
            val x3 = x * cr - y * sr; val y3 = x * sr + y * cr
            x = x3; y = y3
            out[idx * 3] = cx + x * faceWidth
            out[idx * 3 + 1] = cy + y * faceWidth * width / height
            out[idx * 3 + 2] = z * faceWidth
        }
        return out
    }
}
