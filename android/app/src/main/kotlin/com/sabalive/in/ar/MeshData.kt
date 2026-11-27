package com.sabalive.`in`.ar

import java.nio.ByteBuffer
import java.nio.ByteOrder

/**
 * A baked 3D model of the AR filters (tool/ar_assets/README.md): triangles with normals, optional texture coordinates and an optional second pose of every vertex
 * (a morph target: the butterfly's raised wings).
 *
 * Model space: x to the right, y UP, z toward the viewer, normalised by the exporter (a crown's ring is 1 wide, a pair of glasses is 1 wide with the lens plane at z = 0).
 *
 * File layout, little endian: "SMSH", version u32 (1), vertex count u32, index count u32, flags u32 (bit 0 = texture coordinates, bit 1 = morph pose), bounding box 6 x f32
 * (min xyz, max xyz), positions 3 x f32 per vertex, normals 3 x f32, [texture coordinates 2 x f32], [morph positions 3 x f32], indices u16.
 */
class MeshData(
    val positions: FloatArray,
    val normals: FloatArray,
    val uvs: FloatArray?,
    val morph: FloatArray?,
    val indices: ShortArray,
    val boundsMin: Vec3,
    val boundsMax: Vec3,
) {
    val vertexCount: Int get() = positions.size / 3
    val triangleCount: Int get() = indices.size / 3

    /** The position of vertex [i] with the morph pose mixed in by [amount] (0 = the base pose). */
    fun positionAt(i: Int, amount: Float): Vec3 {
        val m = morph
        val x = positions[i * 3]; val y = positions[i * 3 + 1]; val z = positions[i * 3 + 2]
        if (m == null || amount == 0f) return Vec3(x, y, z)
        return Vec3(x + (m[i * 3] - x) * amount, y + (m[i * 3 + 1] - y) * amount, z + (m[i * 3 + 2] - z) * amount)
    }

    companion object {
        private const val MAGIC = 0x48534D53 // "SMSH" little endian

        /** Reads a baked model; throws [IllegalArgumentException] for anything that is not one (the app then simply has no such model). */
        fun parse(bytes: ByteArray): MeshData {
            require(bytes.size >= 48) { "mesh file too short" }
            val b = ByteBuffer.wrap(bytes).order(ByteOrder.LITTLE_ENDIAN)
            require(b.int == MAGIC) { "not a mesh file" }
            val version = b.int
            require(version == 1) { "mesh version $version" }
            val n = b.int
            val ni = b.int
            val flags = b.int
            require(n in 1..65535 && ni in 3..300_000 && ni % 3 == 0) { "mesh size $n / $ni" }
            val hasUv = flags and 1 != 0
            val hasMorph = flags and 2 != 0
            val min = Vec3(b.float, b.float, b.float)
            val max = Vec3(b.float, b.float, b.float)
            val need = n * 12 * (2 + (if (hasMorph) 1 else 0)) + (if (hasUv) n * 8 else 0) + ni * 2
            require(b.remaining() >= need) { "mesh data truncated" }
            fun floats(count: Int) = FloatArray(count).also { b.asFloatBuffer().get(it); b.position(b.position() + count * 4) }
            val pos = floats(n * 3)
            val nrm = floats(n * 3)
            val uv = if (hasUv) floats(n * 2) else null
            val mor = if (hasMorph) floats(n * 3) else null
            val idx = ShortArray(ni).also { b.asShortBuffer().get(it) }
            for (s in idx) require((s.toInt() and 0xFFFF) < n) { "index out of range" }
            return MeshData(pos, nrm, uv, mor, idx, min, max)
        }
    }
}
