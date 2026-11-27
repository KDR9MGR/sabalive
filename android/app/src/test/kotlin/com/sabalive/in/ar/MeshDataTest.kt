package com.sabalive.`in`.ar

import java.io.File
import java.nio.ByteBuffer
import java.nio.ByteOrder
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Test

/** The baked 3D models the app ships (src/main/assets/ar/meshes) and the parser that reads them. */
class MeshDataTest {
    private val dir = File("src/main/assets/ar/meshes")

    private fun load(name: String) = MeshData.parse(File(dir, "$name.bin").readBytes())

    @Test fun everyModelTheEffectsNeedIsThereAndReads() {
        for (m in ArModel.values()) {
            val mesh = load(m.asset)
            assertTrue("${m.asset} has triangles", mesh.triangleCount > 10)
            assertEquals(mesh.vertexCount * 3, mesh.positions.size)
            assertEquals(mesh.vertexCount * 3, mesh.normals.size)
            for (s in mesh.indices) assertTrue((s.toInt() and 0xFFFF) < mesh.vertexCount)
            if (m.texture != null) {
                assertNotNull("${m.asset} needs texture coordinates", mesh.uvs)
                assertTrue(File(dir, "${m.texture}.png").exists())
            }
        }
    }

    @Test fun normalsAreUnitLength() {
        for (m in ArModel.values()) {
            val mesh = load(m.asset)
            for (i in 0 until mesh.vertexCount) {
                val l = Math.sqrt((mesh.normals[i * 3] * mesh.normals[i * 3] + mesh.normals[i * 3 + 1] * mesh.normals[i * 3 + 1] + mesh.normals[i * 3 + 2] * mesh.normals[i * 3 + 2]).toDouble())
                assertEquals("${m.asset} vertex $i", 1.0, l, 0.02)
            }
        }
    }

    @Test fun theCrownIsOneWideStandsOnTheOriginAndPointsUp() {
        val c = load("crown")
        assertEquals(1f, c.boundsMax.x - c.boundsMin.x, 0.01f)
        assertEquals(0f, c.boundsMin.y, 0.001f)
        assertTrue("taller than wide?", c.boundsMax.y in 0.3f..0.7f)
    }

    @Test fun theGlassesAreOneWideWithTheLensPlaneAtZeroAndTheArmsGoingBack() {
        val f = load("glasses_frame")
        val l = load("glasses_lens")
        assertEquals(1f, f.boundsMax.x - f.boundsMin.x, 0.01f)
        assertEquals(0f, f.boundsMax.z, 0.01f)
        assertTrue("arms reach back", f.boundsMin.z < -0.6f)
        assertTrue("the lenses sit inside the frame", l.boundsMin.x > f.boundsMin.x && l.boundsMax.x < f.boundsMax.x)
        assertTrue(Math.abs(l.boundsMax.z) < 0.05f)
    }

    @Test fun theButterflyHasASecondPoseAndFlapsUpward() {
        val b = load("butterfly")
        assertNotNull(b.morph)
        assertEquals(1f, b.boundsMax.x - b.boundsMin.x, 0.01f)
        var maxZ = -1f
        for (i in 0 until b.vertexCount) maxZ = Math.max(maxZ, b.positionAt(i, 1f).z)
        assertTrue("the raised pose lifts the wings toward the viewer", maxZ > b.boundsMax.z + 0.2f)
        // morph 0 is the base pose exactly
        for (i in 0 until b.vertexCount step 17) assertEquals(b.positions[i * 3], b.positionAt(i, 0f).x, 0f)
    }

    @Test fun badFilesAreRefusedNotCrashed() {
        val good = File(dir, "crown.bin").readBytes()
        for (bytes in listOf(ByteArray(0), ByteArray(60), good.copyOf(good.size - 10), "XXXX".toByteArray() + good.copyOfRange(4, good.size))) {
            try { MeshData.parse(bytes); fail("accepted a bad file") } catch (e: IllegalArgumentException) { /* expected */ }
        }
        // an index pointing past the vertices
        val bad = good.copyOf()
        ByteBuffer.wrap(bad).order(ByteOrder.LITTLE_ENDIAN).putShort(bad.size - 2, 30000.toShort())
        try { MeshData.parse(bad); fail("accepted an out-of-range index") } catch (e: IllegalArgumentException) { /* expected */ }
    }

    @Test fun shadingLightsTheFacingSideMoreAndIsTwoSided() {
        val lit = ArShading.shade(-0.4f, -0.6f, -0.7f, 1f, 1f, 1f, 0f, 10f)[0]    // facing the light
        val dark = ArShading.shade(0.7f, 0.5f, -0.3f, 1f, 1f, 1f, 0f, 10f)[0]     // facing away from it
        assertTrue(lit > dark)
        // a normal pointing away from the camera is flipped, so the back of a thin shell is lit the same as the front
        val front = ArShading.shade(0.2f, -0.1f, -1f, 1f, 1f, 1f, 0.5f, 20f)
        val back = ArShading.shade(-0.2f, 0.1f, 1f, 1f, 1f, 1f, 0.5f, 20f)
        for (c in 0..2) assertEquals(front[c], back[c], 1e-5f)
        // a highlight appears where the normal is the half vector, and only when there is any specular
        val shiny = ArShading.shade(-0.2f, -0.3f, -0.9f, 0.2f, 0.2f, 0.2f, 1f, 40f)[0]
        val matte = ArShading.shade(-0.2f, -0.3f, -0.9f, 0.2f, 0.2f, 0.2f, 0f, 40f)[0]
        assertTrue(shiny > matte)
    }
}
