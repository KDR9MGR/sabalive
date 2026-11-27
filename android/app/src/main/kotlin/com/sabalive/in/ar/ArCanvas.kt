package com.sabalive.`in`.ar

/** The flat pictures of the AR filters (assets/ar/sprites/<asset>.png, drawn by tool/ar_assets/sprites.dart). */
enum class ArSprite(val asset: String) {
    HEART("heart"),
    SPARKLE("sparkle"),
    GLOW("glow"),
    PETAL("petal"),
    FLOWER("flower"),
    PEARL("pearl"),
    HALO("halo"),
    HEART_GLASSES("heart_glasses"),
    FLOWER_WREATH("flower_wreath"),
}

/** The 3D models (assets/ar/meshes/<asset>.bin, plus <texture>.png when there is one). */
enum class ArModel(val asset: String, val texture: String?) {
    CROWN("crown", "crown"),
    GLASSES_FRAME("glasses_frame", null),
    GLASSES_LENS("glasses_lens", null),
    BUTTERFLY("butterfly", "butterfly"),
}

/** A colour that multiplies a sprite's own colours. */
class Tint(val r: Float, val g: Float, val b: Float) {
    companion object {
        val WHITE = Tint(1f, 1f, 1f)
        val PINK = Tint(1f, 0.72f, 0.82f)
        val ROSE = Tint(1f, 0.55f, 0.68f)
        val RED = Tint(1f, 0.46f, 0.52f)
        val GOLD = Tint(1f, 0.85f, 0.45f)
        val BLUSH = Tint(1f, 0.52f, 0.66f)
    }
}

/** How a 3D model is lit and coloured: the colour multiplies the texture (or is the colour when there is none). */
class MeshStyle(
    val r: Float = 1f,
    val g: Float = 1f,
    val b: Float = 1f,
    val alpha: Float = 1f,
    val specular: Float = 0.5f,
    val shininess: Float = 32f,
    /** 0..1 between the model's base pose and its second pose (the butterfly's wings). */
    val morph: Float = 0f,
    /** 0..1: how much of [r], [g], [b] REPLACES the texture's colour (0 = they only multiply it). A gold that has no blue in its texture needs some. */
    val flatten: Float = 0f,
)

/**
 * What an effect draws on. [sprite] puts a picture centred on (cx, cy) in overlay pixels, w x h pixels, turned clockwise by [rotation] radians; later calls land on top
 * of earlier ones. [mesh] draws a 3D model with [matrix] (column-major, model -> overlay world, see [Mat4.onFace]); 3D models hide each other by depth, and a sprite is
 * always on top of the models drawn before it.
 */
interface ArCanvas {
    val width: Float
    val height: Float

    companion object {
        /** A sprite depth that is in front of everything (the default). */
        const val NEAR = -1e6f
    }

    /**
     * [depth] is the sprite's place away from the camera in overlay pixels: a sprite behind the head (see [occluder]) or behind a model is hidden where they cover it.
     * Sprites never hide anything themselves.
     */
    fun sprite(
        sprite: ArSprite,
        cx: Float,
        cy: Float,
        w: Float,
        h: Float,
        rotation: Float = 0f,
        alpha: Float = 1f,
        tint: Tint = Tint.WHITE,
        additive: Boolean = false,
        depth: Float = NEAR,
    )

    fun mesh(model: ArModel, matrix: FloatArray, style: MeshStyle)

    /** An invisible head: it hides whatever is drawn behind it afterwards (the far arm of the glasses, hearts that orbit behind the head). [matrix] is a model -> overlay matrix of a unit sphere, see [ArHead]. */
    fun occluder(matrix: FloatArray)
}

/** One AR filter: draws itself for the face of this moment. */
interface ArEffect {
    val id: String

    /** [t] seconds since the filter was switched on, [dt] seconds since the last drawn frame. [face] carries its own [FaceFrame.presence] for fading in and out. */
    fun render(canvas: ArCanvas, face: FaceFrame, t: Float, dt: Float)
}
