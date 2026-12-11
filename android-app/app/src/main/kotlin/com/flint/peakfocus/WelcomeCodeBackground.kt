package com.flint.peakfocus

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Paint
import android.graphics.Rect
import android.graphics.RectF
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
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.asAndroidBitmap
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.drawIntoCanvas
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.clearAndSetSemantics
import com.flint.peakfocus.core.common.ui.rememberReducedMotion
import kotlin.math.PI
import kotlin.math.pow
import kotlin.math.sin
import kotlin.random.Random

/**
 * Golden Hour welcome background: a still photographic plate with every
 * motion drawn in code on one 12-second periodic clock.
 *
 * Nothing is added over the photo's grass, leaves or water: those motions are
 * the plate's own pixels, redrawn as overlapping tiles whose displacement is a
 * smooth field (a travelling-gust warp for foliage, a perspective ripple for
 * the river), so the existing scene moves without any new blades, leaves or
 * streaks being drawn. River glints flow downstream inside the reflection,
 * mist drifts across the valley and birds cross the sky. The plate itself
 * stays locked - no global drift. No video file.
 *
 * Rendering: the plate is a cached graphics layer; the overlay canvas draws
 * warped copies of a few plate regions plus a few dozen cheap primitives on a
 * 20fps ambient clock. Under reduced motion the clock holds one still frame.
 * Decorative only - native chrome is drawn separately by [WelcomeVideoChrome].
 */
@Composable
fun WelcomeCodeBackground(modifier: Modifier = Modifier) {
    val reduced = rememberReducedMotion()
    val context = LocalContext.current
    val plate = remember(context) {
        BitmapFactory.decodeResource(context.resources, R.drawable.welcome_plate).asImageBitmap()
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
            with(scene) { draw(plate, t) }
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

private data class Bird(
    val dx: Float,
    val dy: Float,
    val size: Float,
    val phase: Float,
)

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

private fun smoothstep(edge0: Float, edge1: Float, x: Float): Float {
    val v = ((x - edge0) / (edge1 - edge0)).coerceIn(0f, 1f)
    return v * v * (3f - 2f * v)
}

/** Maps plate pixels to canvas pixels exactly like the cropped plate layer. */
private class PlateMapping(
    private val plateW: Int,
    private val plateH: Int,
    private val size: Size,
) {
    private val cover = maxOf(size.width / plateW, size.height / plateH)
    private val cropX = (plateW * cover - size.width) / 2f
    private val cropY = (plateH * cover - size.height) / 2f
    private val centreX = size.width / 2f
    private val centreY = size.height / 2f

    fun x(px: Float): Float = centreX + (px * cover - cropX - centreX) * PLATE_SCALE
    fun y(py: Float): Float = centreY + (py * cover - cropY - centreY) * PLATE_SCALE
}

private class GoldenHourMotion {
    private val paint = Paint(Paint.FILTER_BITMAP_FLAG)

    private val birds: List<Bird> = buildList {
        val rng = Random(99)
        repeat(11) {
            add(
                Bird(
                    dx = (rng.nextFloat() - 0.5f) * 130f,
                    dy = (rng.nextFloat() - 0.5f) * 44f,
                    size = 3.5f + rng.nextFloat() * 3f,
                    phase = rng.nextFloat() * TAU,
                ),
            )
        }
    }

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

    private val sparkleColors = listOf(
        Color(0xFFFFC36B), Color(0xFFFFE3A3), Color(0xFFD98A4C), Color(0xFF8A5A34),
    )

    fun DrawScope.draw(plate: ImageBitmap, t: Float) {
        val s = size.width / REF_W
        val bmp = plate.asAndroidBitmap()
        val map = PlateMapping(bmp.width, bmp.height, size)

        // --- River: perspective ripple over the water band ----------------
        // The band is redrawn as overlapping horizontal slices whose
        // displacement is one smooth field across the whole width (no
        // independent rectangular sections). Weight fades to zero at the
        // band's top and bottom, so it melts into the static bank/grass, and
        // grows toward the viewer for a natural far-calm/near-active river.
        warp(
            plate = bmp, map = map,
            srcX = 0f, srcY = 505f, srcW = 720f, srcH = 163f,
            rows = 7, cols = 2, overlap = 12f,
        ) { band, col ->
            val bump = sin(band * TAU / 2f).pow(0.8f)
            val persp = 0.35f + 0.65f * band
            val dx = sin(t * TAU / 6f - band * 4.6f + col * 1.4f) * bump * persp * 2.4f * s
            val dy = sin(t * TAU / 4f - band * 6.2f + col * 0.9f) * bump * 1.1f * s
            Offset(dx, dy)
        }

        // --- Tree canopy: leaf clusters with independent phases -----------
        // The canopy is the branch hanging from the top-left corner. Weight
        // fades to zero on every region edge (no seam against the static
        // sky) and is largest among the hanging leaf tips, with a phase per
        // cluster so neighbouring twigs do not move in lockstep.
        warp(
            plate = bmp, map = map,
            srcX = 0f, srcY = 0f, srcW = 380f, srcH = 400f,
            rows = 5, cols = 3, overlap = 16f,
        ) { band, col ->
            val weight = sin(band * TAU / 2f).pow(0.5f) *
                sin(col * TAU / 2f).pow(0.4f) * (0.4f + 0.6f * band)
            // Smooth phase field (no per-tile hash), so neighbouring tiles
            // stay continuous while separate twigs still swing differently.
            val cluster = sin(band * 4.1f + col * 2.3f) * 1.8f
            Offset(
                x = sin(t * TAU / 4f + cluster - band * 2.5f) * weight * 2.6f * s,
                y = sin(t * TAU / 3f + cluster * 1.3f - band * 1.8f) * weight * 0.8f * s,
            )
        }

        // --- Foreground grass: travelling gusts, anchored at the ground -----
        warp(
            plate = bmp, map = map,
            srcX = 0f, srcY = 870f, srcW = 720f, srcH = 410f,
            rows = 6, cols = 4, overlap = 18f,
        ) { band, col ->
            val seam = smoothstep(0f, 0.16f, band)
            val weight = seam * (0.6f + 0.4f * (1f - band))
            val gust = sin(t * TAU / 3f - col * 2.8f + band * 1.6f) * 0.6f +
                sin(t * TAU / 6f - col * 1.3f + band * 2.7f) * 0.4f
            Offset(
                x = gust * weight * 2.4f * s,
                y = sin(t * TAU / 4f - col * 3.4f + band * 2.2f) * weight * 0.7f * s,
            )
        }

        // --- River glints: downstream flow along the reflection ------------
        val sunX = size.width * 0.5f
        for (spark in sparkles) {
            val flow = (spark.row + t * spark.flowCycles / LOOP_SECONDS) % 1f
            // Perspective: rows accelerate and widen toward the viewer.
            val y = map.y(510f + flow.pow(1.35f) * 150f)
            val spread = (22f + flow * 250f) * s
            val lateral = sin(t * TAU / spark.lateralPeriod + spark.phase) * 2.2f * s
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

        // --- Mist drifting across the valley ------------------------------
        for (i in 0 until 2) {
            val p = (t / LOOP_SECONDS + i * 0.5f) % 1f
            val mx = size.width * (p * 1.3f - 0.15f)
            val my = map.y(452f + i * 58f)
            val radius = (250f + i * 90f) * s
            drawRect(
                brush = Brush.radialGradient(
                    colors = listOf(Color(0xFFFFE9C4).copy(alpha = 0.05f), Color.Transparent),
                    center = Offset(mx, my),
                    radius = radius,
                ),
                topLeft = Offset(mx - radius, my - radius * 0.45f),
                size = Size(radius * 2f, radius * 0.9f),
            )
        }

        // Birds crossing the sky, fading in/out at the screen edges.
        drawFlock(t, birds, s, offsetSeconds = 0f)
        drawFlock(t, birds.take(4), s, offsetSeconds = 6.5f, scaleDown = 0.72f)
    }

    /**
     * Redraws a plate region as overlapping tiles, each translated by the
     * displacement [offset] evaluated at the tile centre. The field is smooth
     * and neighbours overlap, so adjacent tiles differ by sub-pixel amounts:
     * one continuous warp rather than independent sections.
     */
    private fun DrawScope.warp(
        plate: Bitmap,
        map: PlateMapping,
        srcX: Float,
        srcY: Float,
        srcW: Float,
        srcH: Float,
        rows: Int,
        cols: Int,
        overlap: Float,
        offset: (bandFrac: Float, colFrac: Float) -> Offset,
    ) {
        val tileH = srcH / rows
        val tileW = srcW / cols
        for (row in 0 until rows) {
            val bandFrac = (row + 0.5f) / rows
            val sy = srcY + row * tileH
            val sh = minOf(tileH + overlap, plate.height - sy)
            if (sh <= 0f) continue
            for (col in 0 until cols) {
                val colFrac = (col + 0.5f) / cols
                val sx = srcX + col * tileW
                val sw = minOf(tileW + overlap, plate.width - sx)
                if (sw <= 0f) continue
                val d = offset(bandFrac, colFrac)
                val src = Rect(sx.toInt(), sy.toInt(), (sx + sw).toInt(), (sy + sh).toInt())
                val dst = RectF(
                    map.x(src.left.toFloat()) + d.x,
                    map.y(src.top.toFloat()) + d.y,
                    map.x(src.right.toFloat()) + d.x,
                    map.y(src.bottom.toFloat()) + d.y,
                )
                drawIntoCanvas { it.nativeCanvas.drawBitmap(plate, src, dst, paint) }
            }
        }
    }

    private fun DrawScope.drawFlock(t: Float, flock: List<Bird>, s: Float, offsetSeconds: Float, scaleDown: Float = 1f) {
        val progress = ((t + offsetSeconds) % LOOP_SECONDS) / LOOP_SECONDS
        val headX = size.width * 1.18f - progress * size.width * 1.45f
        val headY = oy(212f) + sin(progress * PI.toFloat() * 2f) * oy(20f)
        val edgeFade = minOf(progress / 0.08f, (1f - progress) / 0.08f, 1f).coerceIn(0f, 1f)
        for (bird in flock) {
            val bx = headX + bird.dx * s * scaleDown + progress * bird.dx * s * 0.6f +
                sin(progress * PI.toFloat() * 4f + bird.phase) * 4f * s
            val by = headY + bird.dy * s * scaleDown + sin(t * 0.9f + bird.phase) * 3f * s
            if (bx < -30f || bx > size.width + 30f) continue
            val flap = sin(t * 3f + bird.phase)
            val wing = bird.size * s * scaleDown
            val lift = flap * wing * 0.55f
            val path = Path().apply {
                moveTo(bx - wing, by - lift)
                quadraticBezierTo(bx - wing * 0.35f, by + wing * 0.18f, bx, by)
                quadraticBezierTo(bx + wing * 0.35f, by + wing * 0.18f, bx + wing, by - lift)
            }
            drawPath(
                path,
                Color(0xFF14161F).copy(alpha = 0.65f * edgeFade),
                style = Stroke(width = 1.5f * s * scaleDown, cap = StrokeCap.Round),
            )
        }
    }

    private fun DrawScope.oy(y: Float): Float = y * (size.width / REF_W)
}
