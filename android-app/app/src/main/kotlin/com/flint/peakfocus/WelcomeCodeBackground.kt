package com.flint.peakfocus

import android.annotation.SuppressLint
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.BitmapShader
import android.graphics.Paint
import android.graphics.Shader
import android.os.Build
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameMillis
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.asAndroidBitmap
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.graphics.drawscope.drawIntoCanvas
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.clearAndSetSemantics
import com.flint.peakfocus.core.common.ui.rememberReducedMotion
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.pow
import kotlin.math.sin
import kotlin.random.Random

/**
 * Golden Hour welcome background: a still photographic plate with motion drawn
 * in code on one 12-second periodic clock.
 *
 * The plate is never warped as a whole. On Android 13+ a small AGSL shader
 * displaces pixels only inside masked regions - river water and foreground
 * grass - each with its own smooth field:
 *  - water flows downstream (toward the viewer) along the river channel,
 *    with the banks and shoreline pinned by a zero-weight edge;
 *  - grass bends from anchored roots under a travelling breeze, with the
 *    ground and the grass/water boundary left still.
 * The tree is deliberately static: on a single photographic plate the leaves
 * cannot be separated from the branches, so no canopy pixel is ever moved.
 * Outside the masks every pixel is identical to the plate. River glints flow
 * downstream over the water band.
 *
 * Below Android 13 the RuntimeShader is unavailable and the plate stays still
 * (glints only). Under reduced motion the clock holds one frame.
 * Decorative only - native chrome is drawn separately by [WelcomeVideoChrome].
 */
@Composable
fun WelcomeCodeBackground(modifier: Modifier = Modifier) {
    val reduced = rememberReducedMotion()
    val context = LocalContext.current
    val plate = remember(context) {
        val bmp = BitmapFactory.decodeResource(context.resources, R.drawable.welcome_plate)
            .copy(Bitmap.Config.ARGB_8888, true)
        removePlateBirdSilhouettes(bmp)
        bmp.asImageBitmap()
    }
    val scene = remember { GoldenHourMotion() }

    // Ambient motion on a throttled clock: every period below is slow, so
    // 50ms steps still read as continuous flow, and the redraw rate stays
    // gentle on low-end/software renderers.
    var t by remember { mutableFloatStateOf(3.25f) }
    if (!reduced) {
        LaunchedEffect(Unit) {
            var lastUpdate = -1L
            while (true) {
                val frameMs = withFrameMillis { it }
                if (lastUpdate < 0 || frameMs - lastUpdate >= FRAME_MS) {
                    t = (frameMs % LOOP_MS) / 1000f
                    lastUpdate = frameMs
                }
            }
        }
    }

    Box(
        modifier
            .fillMaxSize()
            .background(Color(0xFF272D42))
            .clearAndSetSemantics { },
    ) {
        // Cached plate layer: constant scale, locked in place.
        Image(
            bitmap = plate,
            contentDescription = null,
            contentScale = ContentScale.Crop,
            modifier = Modifier
                .fillMaxSize()
                .graphicsLayer {
                    scaleX = PLATE_SCALE
                    scaleY = PLATE_SCALE
                }
                .clearAndSetSemantics { },
        )
        Canvas(
            Modifier
                .fillMaxSize()
                .clearAndSetSemantics { },
        ) {
            with(scene) { draw(plate, t, reduced) }
        }
    }
}

private const val LOOP_MS = 12_000L
private const val LOOP_SECONDS = 12f
private const val FRAME_MS = 50L

/** Reference frame overlays are drawn in; scaled to the canvas width. */
private const val REF_W = 390f

/** Matches the plate Image graphicsLayer scale. */
private const val PLATE_SCALE = 1.02f

private val TAU = (2.0 * PI).toFloat()

/** Shader clock frequencies are 2*PI*k/12 so every term loops on the 12s clock. */
private const val W4 = 2.0944f // k = 4 -> 3s
private const val W2 = 1.0472f // k = 2 -> 6s
private const val W1 = 0.5236f // k = 1 -> 12s
private const val W3 = 1.5708f // k = 3 -> 4s

private data class Sparkle(
    val row: Float,
    val offset: Float,
    val length: Float,
    val shade: Int,
    val phase: Float,
    val twinklePeriod: Float,
    val flowCycles: Int,
    val lateralPeriod: Float,
)

private data class SkyBird(
    val yFrac: Float,
    val sizeRef: Float,
    val periodSec: Float,
    val phase: Float,
    val bobAmpRef: Float,
    val startFrac: Float,
    val driftRef: Float,
    val flapHz: Float,
    val boutSec: Float,
    val wobbleRef: Float,
    val leftToRight: Boolean,
)

/**
 * Removes small static bird silhouettes baked into the welcome plate near the
 * logo/center sky. Clones nearby clean sky pixels from the same plate so no
 * inpainting/AI artwork is introduced and the sky gradient stays continuous.
 *
 * Coordinates are plate pixels (720x1280), identified from dark components in
 * the source image/screen mapping.
 */
private fun removePlateBirdSilhouettes(plate: Bitmap) {
    // The three bird silhouettes baked into the plate, confirmed by direct
    // inspection of enlarged crops (plate coordinates, 720x1280):
    //  - upper-center: core x330-338 y341-349, halo to about x345 y352
    //  - lower-center: core x309-319 y394-400, wing to about x335 y405
    //  - right edge:   core x693-710 y375-390
    // Each tight rectangle (with margin) is filled by horizontal interpolation
    // between the untouched sky pixels just outside it, row by row, so the sky
    // gradient stays continuous and no clone specks or seams can appear.
    // Nothing else in the plate is touched; leaves and branches are preserved.
    data class Rect(val x: Int, val y: Int, val w: Int, val h: Int)
    val rects = listOf(Rect(322, 332, 30, 26), Rect(296, 384, 44, 28), Rect(686, 368, 28, 28))
    val w = plate.width
    val h = plate.height
    val px = IntArray(w * h).also { plate.getPixels(it, 0, w, 0, 0, w, h) }
    for (r in rects) {
        if (r.x < 1 || r.y < 0 || r.x + r.w > w - 1 || r.y + r.h > h) continue
        for (iy in 0 until r.h) {
            val gy = r.y + iy
            val left = px[gy * w + (r.x - 1)]
            val right = px[gy * w + (r.x + r.w)]
            for (ix in 0 until r.w) {
                val f = (ix + 1).toFloat() / (r.w + 1)
                var out = 0xFF shl 24
                for (ch in 0..2) {
                    val sh = 16 - ch * 8
                    val lv = (left shr sh) and 0xFF
                    val rv = (right shr sh) and 0xFF
                    val v = (lv * (1f - f) + rv * f).toInt().coerceIn(0, 255)
                    out = out or (v shl sh)
                }
                px[gy * w + (r.x + ix)] = out
            }
        }
    }
    plate.setPixels(px, 0, w, 0, 0, w, h)
}

/** Maps plate pixels to canvas pixels exactly like the cropped plate layer. */
private class PlateMapping(
    private val plateW: Int,
    private val plateH: Int,
    private val size: androidx.compose.ui.geometry.Size,
) {
    val cover = maxOf(size.width / plateW, size.height / plateH)
    private val cropX = (plateW * cover - size.width) / 2f
    private val cropY = (plateH * cover - size.height) / 2f
    private val centreX = size.width / 2f
    private val centreY = size.height / 2f

    fun x(px: Float): Float = centreX + (px * cover - cropX - centreX) * PLATE_SCALE
    fun y(py: Float): Float = centreY + (py * cover - cropY - centreY) * PLATE_SCALE
}

/**
 * Masked displacement, evaluated per pixel by the GPU (AGSL). Masks are windows
 * in plate-mapped canvas coordinates whose weights reach zero at their edges, so
 * the shoreline, the banks, the tree trunk/branches and the whole rest of the
 * plate are sampled at their exact original position.
 */
private const val AGSL = """
uniform shader content;
uniform float t;
uniform float waterTop;
uniform float waterBottom;
uniform float grassTop;
uniform float grassBottom;
uniform float waterAmp;
uniform float grassAmp;
uniform float plateScale;
uniform float plateOffsetX;
uniform float plateOffsetY;

half4 main(float2 coord) {
    float2 shift = float2(0.0);

    // River: downstream flow only - a travelling ripple along the channel,
    // pinned to zero at the banks and shoreline.
    float waterH = max(waterBottom - waterTop, 1.0);
    float wIn = smoothstep(waterTop, waterTop + waterH * 0.2, coord.y)
             * (1.0 - smoothstep(waterBottom - waterH * 0.2, waterBottom, coord.y));
    float depth = clamp((coord.y - waterTop) / waterH, 0.0, 1.0);
    float ripple = sin(coord.y * 0.05 - t * $W4)
                 + 0.6 * sin(coord.y * 0.013 - t * $W1 + coord.x * 0.004)
                 + 0.3 * sin(coord.x * 0.02 + t * $W2);
    shift.y += wIn * waterAmp * (0.35 + 0.65 * depth) * ripple;

    // Grass: anchored roots/ground, upper blades bend in a gentle breeze.
    // A slow gust travels across the field so groups sway at different phases.
    float grassH = max(grassBottom - grassTop, 1.0);
    float g = clamp((coord.y - grassTop) / grassH, 0.0, 1.0);
    float topFade = smoothstep(0.0, 0.18, g);
    float rootFade = 1.0 - smoothstep(0.62, 1.0, g);
    float weight = topFade * rootFade;
    float breeze = 0.35 + 0.65 * sin(coord.x * 0.0028 - t * $W1 * 0.7);
    float gust = 0.38 * sin(coord.x * 0.007 - t * $W2)
               + 0.28 * sin(coord.x * 0.018 + t * $W3 * 0.8 + g * 1.6)
               + 0.20 * sin(coord.x * 0.034 - t * $W4 * 0.7 + g * 3.2)
               + 0.14 * sin(coord.x * 0.052 + t * $W2 + g * 2.4);
    // Sideways bend plus a small tip lift so blades read as bending, not sliding.
    shift.x += weight * grassAmp * (0.35 + 0.65 * breeze) * gust;
    shift.y += weight * grassAmp * (0.05 * sin(coord.x * 0.014 - t * $W2 + 1.2)
             + 0.04 * sin(coord.x * 0.031 + t * $W3 + g * 2.0));

    // The plate is mapped explicitly here, so the bitmap shader stays in its
    // own pixel space: screen = plate * plateScale + plateOffset.
    float2 plateCoord = (coord + shift - float2(plateOffsetX, plateOffsetY)) / plateScale;
    return content.eval(plateCoord);
}
"""

private class GoldenHourMotion {
    private val sparkles: List<Sparkle> = buildList {
        val rng = Random(123)
        val twinkles = floatArrayOf(2f, 3f, 4f)
        val laterals = floatArrayOf(3f, 4f, 6f)
        repeat(32) {
            add(
                Sparkle(
                    row = rng.nextFloat(),
                    offset = (rng.nextFloat() - 0.5f) * 2f,
                    length = 5f + rng.nextFloat() * 22f,
                    shade = rng.nextInt(4),
                    phase = rng.nextFloat() * TAU,
                    twinklePeriod = twinkles[rng.nextInt(twinkles.size)],
                    flowCycles = if (rng.nextBoolean()) 1 else 2,
                    lateralPeriod = laterals[rng.nextInt(laterals.size)],
                ),
            )
        }
    }

    private val birds: List<SkyBird> = listOf(
        // 13 birds redistributed: 10 upper / 3 lower (~75% upper when visible).
        // Mixed group sizes: solo, pair, trio, flock of 4 above; trio below.
        // Flock periods divide the 12s loop: 12s slow, 6s moderate, 4s fast.
        // Solo: one distant bird, LTR, slow, highest lane.
        SkyBird(yFrac = 0.075f, sizeRef = 8f, periodSec = 12f, phase = 0.0f, bobAmpRef = 1.6f, startFrac = 0.555f, driftRef = 5f, flapHz = 9f / 12f, boutSec = 6f, wobbleRef = 6f, leftToRight = true),
        // Pair: diagonal duo, LTR, moderate.
        SkyBird(yFrac = 0.098f, sizeRef = 11.5f, periodSec = 6f, phase = 1.4f, bobAmpRef = 1.7f, startFrac = 0.295f, driftRef = 6f, flapHz = 11f / 12f, boutSec = 4f, wobbleRef = 5f, leftToRight = true),
        SkyBird(yFrac = 0.112f, sizeRef = 10.5f, periodSec = 6f, phase = 3.2f, bobAmpRef = 1.4f, startFrac = 0.257f, driftRef = 4f, flapHz = 13f / 12f, boutSec = 3f, wobbleRef = 8f, leftToRight = true),
        // Trio: loose V, RTL, fast.
        SkyBird(yFrac = 0.147f, sizeRef = 10f, periodSec = 4f, phase = 4.1f, bobAmpRef = 1.5f, startFrac = 0.536f, driftRef = 4f, flapHz = 14f / 12f, boutSec = 4f, wobbleRef = 5f, leftToRight = false),
        SkyBird(yFrac = 0.135f, sizeRef = 9f, periodSec = 4f, phase = 5.6f, bobAmpRef = 1.2f, startFrac = 0.496f, driftRef = 3f, flapHz = 12f / 12f, boutSec = 6f, wobbleRef = 7f, leftToRight = false),
        SkyBird(yFrac = 0.160f, sizeRef = 8.5f, periodSec = 4f, phase = 0.8f, bobAmpRef = 1.8f, startFrac = 0.461f, driftRef = 5f, flapHz = 15f / 12f, boutSec = 3f, wobbleRef = 9f, leftToRight = false),
        // Flock of 4: loose diamond/V, LTR, slow and large.
        SkyBird(yFrac = 0.110f, sizeRef = 13f, periodSec = 12f, phase = 2.5f, bobAmpRef = 2.0f, startFrac = 0.007f, driftRef = 7f, flapHz = 10f / 12f, boutSec = 4f, wobbleRef = 5f, leftToRight = true),
        SkyBird(yFrac = 0.098f, sizeRef = 12f, periodSec = 12f, phase = 4.3f, bobAmpRef = 1.6f, startFrac = 0.972f, driftRef = 5f, flapHz = 12f / 12f, boutSec = 6f, wobbleRef = 7f, leftToRight = true),
        SkyBird(yFrac = 0.122f, sizeRef = 12.5f, periodSec = 12f, phase = 5.9f, bobAmpRef = 1.9f, startFrac = 0.967f, driftRef = 6f, flapHz = 9f / 12f, boutSec = 3f, wobbleRef = 6f, leftToRight = true),
        SkyBird(yFrac = 0.112f, sizeRef = 11f, periodSec = 12f, phase = 1.9f, bobAmpRef = 1.4f, startFrac = 0.922f, driftRef = 4f, flapHz = 13f / 12f, boutSec = 6f, wobbleRef = 9f, leftToRight = true),
        // Lower trio: quiet diagonal/V group in the tagline-sun corridor.
        SkyBird(yFrac = 0.385f, sizeRef = 7.5f, periodSec = 12f, phase = 3.3f, bobAmpRef = 1.2f, startFrac = 0.783f, driftRef = 4f, flapHz = 11f / 12f, boutSec = 4f, wobbleRef = 5f, leftToRight = true),
        SkyBird(yFrac = 0.372f, sizeRef = 7f, periodSec = 12f, phase = 5.1f, bobAmpRef = 1.0f, startFrac = 0.743f, driftRef = 3f, flapHz = 13f / 12f, boutSec = 6f, wobbleRef = 7.5f, leftToRight = true),
        SkyBird(yFrac = 0.397f, sizeRef = 6.5f, periodSec = 12f, phase = 0.7f, bobAmpRef = 1.3f, startFrac = 0.713f, driftRef = 5f, flapHz = 10f / 12f, boutSec = 3f, wobbleRef = 8.5f, leftToRight = true),
    )

    private val sparkleColors = listOf(
        Color(0xFFFFC36B), Color(0xFFFFE3A3), Color(0xFFD98A4C), Color(0xFF8A5A34),
    )

    private val paint = Paint(Paint.FILTER_BITMAP_FLAG or Paint.ANTI_ALIAS_FLAG)
    private var runtimeShader: android.graphics.RuntimeShader? = null

    fun DrawScope.draw(plate: ImageBitmap, t: Float, reduced: Boolean) {
        val s = size.width / REF_W
        val bmp = plate.asAndroidBitmap()
        val map = PlateMapping(bmp.width, bmp.height, size)

        drawMaskedMotion(bmp, map, t, s)
        drawGlints(map, t, s)
        if (!reduced) drawBirds(t, s)
    }

    /**
     * Draws the AGSL-displaced bands over the plate. On platforms without
     * RuntimeShader (below Android 13) the plate simply stays still.
     */
    @SuppressLint("NewApi")
    private fun DrawScope.drawMaskedMotion(plate: Bitmap, map: PlateMapping, t: Float, s: Float) {
        if (Build.VERSION.SDK_INT < 33) return
        val shader = ensureShader(plate) ?: return
        shader.setFloatUniform("t", t)
        shader.setFloatUniform("waterTop", map.y(845f))
        shader.setFloatUniform("waterBottom", map.y(965f))
        shader.setFloatUniform("grassTop", map.y(870f))
        shader.setFloatUniform("grassBottom", size.height)
        shader.setFloatUniform("waterAmp", 1.3f * s)
        shader.setFloatUniform("grassAmp", 2.0f * s)
        // Explicit plate mapping: screen = plate * k + offset (matches the
        // cropped, 1.02-scaled plate layer). Sent as uniforms so the shader
        // never depends on the driver honouring a BitmapShader local matrix.
        val k = map.cover * PLATE_SCALE
        shader.setFloatUniform("plateScale", k)
        shader.setFloatUniform("plateOffsetX", size.width / 2f * (1f - PLATE_SCALE) - (720 * map.cover - size.width) / 2f * PLATE_SCALE)
        shader.setFloatUniform("plateOffsetY", size.height / 2f * (1f - PLATE_SCALE) - (1280 * map.cover - size.height) / 2f * PLATE_SCALE)

        val margin = 16f * s
        drawIntoCanvas { canvas ->
            // The canopy is intentionally not warped: with a single photographic
            // plate the leaves cannot be separated cleanly from the branches, so
            // the tree stays perfectly static (no shrinking or deformation).
            canvas.nativeCanvas.drawRect(
                0f, map.y(845f) - margin, size.width, map.y(965f) + margin, paint,
            )
            canvas.nativeCanvas.drawRect(
                0f, map.y(870f) - margin, size.width, size.height, paint,
            )
        }
    }

    @SuppressLint("NewApi")
    private fun ensureShader(plate: Bitmap): android.graphics.RuntimeShader? {
        runtimeShader?.let { return it }
        if (Build.VERSION.SDK_INT < 33) return null
        val shader = android.graphics.RuntimeShader(AGSL)
        val bitmapShader = BitmapShader(plate, Shader.TileMode.CLAMP, Shader.TileMode.CLAMP)
        shader.setInputShader("content", bitmapShader)
        paint.shader = shader
        runtimeShader = shader
        return shader
    }

    private fun DrawScope.drawBirds(t: Float, s: Float) {
        // Two flight regions, both clear of the branding:
        //  - upper sky (yFrac < 30%): lanes above the mark, with a hard guard
        //    around the mark/Flint glyph boxes;
        //  - lower corridor (tagline bottom ~33% to sun top ~45%): lanes inside
        //    it, with guards against entering the tagline band or sun disc.
        val margin = 90f * s
        val travel = size.width + margin * 2f
        birds.forEachIndexed { birdIndex, bird ->
            val p = ((t / bird.periodSec) + bird.startFrac) % 1f
            // Along-track wobble: spacing breathes and speed surges gently
            // instead of the flock translating rigidly.
            val wobble = sin(t * TAU / bird.boutSec + bird.phase) * bird.wobbleRef * s
            val xBase = if (bird.leftToRight) -margin + p * travel else size.width + margin - p * travel
            val x = xBase + wobble
            val arc = sin(p * PI.toFloat()) * bird.driftRef * s
            val y = bird.yFrac * size.height + arc +
                sin(t * (TAU / 6f) + bird.phase) * bird.bobAmpRef * s
            if (x < -margin || x > size.width + margin) return@forEachIndexed
            val fx = x / size.width
            val fy = y / size.height
            if (bird.yFrac < 0.30f) {
                val inMark = fx in 0.42f..0.58f && fy in 0.185f..0.235f
                val inFlint = fx in 0.34f..0.68f && fy in 0.230f..0.295f
                if (inMark || inFlint) return@forEachIndexed
            } else {
                val inTagline = fx in 0.14f..0.86f && fy < 0.345f
                val inSun = fx in 0.28f..0.82f && fy > 0.440f
                if (inTagline || inSun) return@forEachIndexed
            }

            // Fade upper birds out over the top-left canopy instead of drawing
            // them on top of the leaves (they emerge from behind the branch).
            var canopyFade = 1f
            if (bird.yFrac < 0.30f && fy < 0.22f) {
                val edge = 0.40f - fy * 0.8f
                val f0 = ((fx - edge) / 0.12f + 0.5f).coerceIn(0f, 1f)
                canopyFade = f0 * f0 * (3f - 2f * f0)
                if (canopyFade <= 0.01f) return@forEachIndexed
            }
            val variation = ((birdIndex * 37) % 5) / 4f
            val chordScale = 0.90f + 0.20f * variation
            val tailScale = 0.92f + 0.16f * variation
            val wHalf = bird.sizeRef * s
            val dir = if (bird.leftToRight) 1f else -1f
            val depth = (bird.sizeRef / 13f).coerceIn(0.45f, 1f)
            val alpha = (if (bird.yFrac < 0.30f) 0.74f + 0.26f * depth else 0.48f + 0.30f * depth) * canopyFade

            // Flap/glide envelope: flapping bursts alternate with glides held
            // in a shallow dihedral; each bird has its own bout and phase.
            val boutRaw = 0.5f + 0.5f * sin(t * TAU / bird.boutSec + bird.phase * 1.31f)
            val bout = boutRaw * boutRaw * (3f - 2f * boutRaw)
            val flapAmp = 0.10f + 0.90f * bout
            val flap = sin(t * TAU * bird.flapHz + bird.phase)
            // Wing lift: positive tips-up, negative tips-down, glide near +0.2.
            val lift = 0.24f + flapAmp * flap * 0.62f
            val bodyDy = flapAmp * flap * wHalf * 0.05f
            val bankAngle = sin(t * TAU / 12f + bird.phase * 0.7f) * 0.16f * dir
            val cosB = cos(bankAngle)
            val sinB = sin(bankAngle)
            fun pt(lx: Float, ly: Float): Offset {
                val yy = ly + bodyDy
                return Offset(x + lx * cosB - yy * sinB, y + lx * sinB + yy * cosB)
            }

            // Front/below-view silhouette as one filled outline: tapered wings
            // with natural curvature, central body, head bump leaning into the
            // direction of travel, and a notched fan tail. Recognizable at
            // every point of the flap cycle.
            val tipY = -lift * wHalf
            val tipX = wHalf * (0.97f + 0.03f * flapAmp * flap)
            val path = Path()
            val lt = pt(-tipX, tipY)
            val rt = pt(tipX, tipY)
            val lShoulderTop = pt(-0.10f * wHalf, -0.10f * wHalf)
            val headL = pt(-0.06f * wHalf, -0.20f * wHalf)
            val headTop = pt(dir * 0.03f * wHalf, -0.26f * wHalf)
            val headR = pt(0.10f * wHalf, -0.08f * wHalf)
            val rShoulderTop = pt(0.10f * wHalf, -0.10f * wHalf)
            val rBodyLow = pt(0.13f * wHalf, 0.17f * wHalf)
            val tailR = pt(0.17f * wHalf * tailScale, 0.32f * wHalf * tailScale)
            val tailNotch = pt(0f, 0.25f * wHalf)
            val tailL = pt(-0.17f * wHalf * tailScale, 0.32f * wHalf * tailScale)
            val lBodyLow = pt(-0.13f * wHalf, 0.17f * wHalf)
            path.moveTo(lt.x, lt.y)
            path.quadraticBezierTo(
                x - 0.55f * wHalf * cosB, y + (-lift * 0.55f - 0.10f) * wHalf * cosB,
                lShoulderTop.x, lShoulderTop.y,
            )
            path.quadraticBezierTo(headL.x, headL.y, headTop.x, headTop.y)
            path.quadraticBezierTo(headR.x, headR.y, rShoulderTop.x, rShoulderTop.y)
            path.quadraticBezierTo(
                x + 0.55f * wHalf * cosB, y + (-lift * 0.55f - 0.10f) * wHalf * cosB,
                rt.x, rt.y,
            )
            path.quadraticBezierTo(
                x + 0.55f * wHalf * cosB, y + (-lift * 0.45f + 0.20f * chordScale) * wHalf * cosB,
                rBodyLow.x, rBodyLow.y,
            )
            path.quadraticBezierTo(
                x + 0.12f * wHalf * cosB, y + 0.27f * wHalf * cosB,
                tailR.x, tailR.y,
            )
            path.quadraticBezierTo(
                x + 0.05f * wHalf * cosB, y + 0.30f * wHalf * cosB,
                tailNotch.x, tailNotch.y,
            )
            path.quadraticBezierTo(
                x - 0.05f * wHalf * cosB, y + 0.30f * wHalf * cosB,
                tailL.x, tailL.y,
            )
            path.quadraticBezierTo(
                x - 0.12f * wHalf * cosB, y + 0.27f * wHalf * cosB,
                lBodyLow.x, lBodyLow.y,
            )
            path.quadraticBezierTo(
                x - 0.55f * wHalf * cosB, y + (-lift * 0.45f + 0.20f * chordScale) * wHalf * cosB,
                lt.x, lt.y,
            )
            path.close()
            drawPath(path, Color(0xFF14161F).copy(alpha = alpha))
        }
    }

    private fun DrawScope.drawGlints(map: PlateMapping, t: Float, s: Float) {
        val sunX = size.width * 0.5f
        for (spark in sparkles) {
            val flow = (spark.row + t * spark.flowCycles / LOOP_SECONDS) % 1f
            // Perspective: rows accelerate and widen toward the viewer.
            val y = map.y(862f + flow.pow(1.35f) * 98f)
            val spread = (22f + flow * 250f) * s
            val lateral = sin(t * TAU / spark.lateralPeriod + spark.phase) * 1.0f * s
            val cx = sunX + spark.offset * spread + lateral
            val len = (spark.length * 0.5f + flow * 12f) * s
            val tilt = sin(spark.phase + flow * 2f) * 1f * s
            val twinkle = 0.6f + 0.4f * sin(t * TAU / spark.twinklePeriod + spark.phase * 1.7f)
            val edge = sin(flow * PI.toFloat())
            val bank = 1f - (spark.offset * spark.offset).coerceIn(0f, 1f) * 0.7f
            drawLine(
                color = sparkleColors[spark.shade % sparkleColors.size]
                    .copy(alpha = (0.05f + flow * 0.22f) * twinkle * edge * bank),
                start = Offset(cx - len / 2f, y - tilt),
                end = Offset(cx + len / 2f, y + tilt),
                strokeWidth = (0.7f + flow * 1.1f) * s,
                cap = StrokeCap.Round,
            )
        }
    }
}
