// Draws the home screen widget as one picture (ADR 0030; design board "v1 · the widget in three
// sizes"), in dp, then scaled to pixels. Rhythm's colours (lib/theme/rhythm.dart) and Hanken
// Grotesk from the app's own fonts.
//
//   1×1  the gap on two lines ("2h" / "40m"), a strip of Sea glass water at the bottom
//   2×1  the gap and "since lunch"; Sea glass water on the right with the anchor
//   2×2  the gap and "since lunch", the day's rope (knots = logs, anchor at the right end = now),
//        and the water with "TAP TO LOG"
//
// Sizes are picked from the widget's size in dp: two columns wide and two rows tall is the 2×2,
// two columns only is the 2×1, anything else the 1×1 (taller ones stretch its water down).

package build.didi.ankr

import android.content.Context
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.Path
import android.graphics.RectF
import android.graphics.Typeface
import android.os.Build
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sqrt

object WidgetArt {
    private const val SURFACE = 0xFFFFFFFF.toInt()
    private const val INK = 0xFF0D0D0D.toInt()
    private const val INK_MUTED = 0xFF6B6B65.toInt()
    private const val RAIL = 0xFFD6D6D1.toInt()
    private const val ACCENT = 0xFF14B8A6.toInt()
    private const val ACCENT_TEXT = 0xFF0F766E.toInt()
    private const val ON_ACCENT = 0xFF042F2B.toInt()
    private const val SHADOW = 0x40042F2B

    /** Two cells, in dp, is at least this much on every launcher. */
    private const val TWO_CELLS_DP = 110

    /** Most pixels one picture may have: a widget's picture travels to the launcher in one parcel. */
    private const val MAX_PIXELS = 180_000f

    private val fonts = HashMap<Int, Typeface>()

    fun draw(context: Context, look: WidgetLook, widthDp: Int, heightDp: Int, density: Float): Bitmap {
        val w = widthDp.toFloat()
        val h = heightDp.toFloat()
        val scale = min(density, sqrt(MAX_PIXELS / (w * h)))
        val bitmap = Bitmap.createBitmap(
            max(1, (w * scale).toInt()),
            max(1, (h * scale).toInt()),
            Bitmap.Config.ARGB_8888,
        )
        val canvas = Canvas(bitmap)
        canvas.scale(scale, scale)

        val radius = cornerRadiusDp(context, density)
        val card = Path().apply { addRoundRect(RectF(0f, 0f, w, h), radius, radius, Path.Direction.CW) }
        canvas.clipPath(card)
        canvas.drawColor(SURFACE)

        val wide = widthDp >= TWO_CELLS_DP
        val tall = heightDp >= TWO_CELLS_DP
        when {
            wide && tall -> drawRope(context, canvas, look, w, h)
            wide -> drawSide(context, canvas, look, w, h)
            else -> drawTile(context, canvas, look, w, h)
        }
        return bitmap
    }

    /** 1×1: the gap on two lines, water at the bottom. */
    private fun drawTile(context: Context, canvas: Canvas, look: WidgetLook, w: Float, h: Float) {
        val s = min(w, h) / 76f
        val lines = look.tile.split('\n')
        val pad = if (lines.any { it.length > 6 }) 9f * s else 12f * s
        val paint = text(context, 800, INK)
        paint.textSize = fit(paint, lines, w - 2 * pad, if (lines.any { it.length > 6 }) 14f * s else 22f * s)
        val lineHeight = paint.textSize * 1.04f
        var baseline = 10f * s + paint.textSize * 0.8f
        for (line in lines) {
            canvas.drawText(line, pad, baseline, paint)
            baseline += lineHeight
        }
        water(canvas, w, h, h - 18f * s, s)
    }

    /** 2×1: the gap and its line on the left, water on the right side with the anchor. */
    private fun drawSide(context: Context, canvas: Canvas, look: WidgetLook, w: Float, h: Float) {
        val s = min(w / 172f, h / 76f)
        val panel = 62f * s
        val left = 16f * s
        val room = w - panel - left - 6f * s
        val big = text(context, 800, INK)
        big.textSize = fit(big, listOf(look.big), room, 22f * s)
        val sub = text(context, 500, if (look.accent) ACCENT_TEXT else INK_MUTED)
        sub.textSize = fit(sub, listOf(look.sub), room, 12f * s)
        val block = big.textSize + 4f * s + sub.textSize
        val top = (h - block) / 2f
        canvas.drawText(look.big, left, top + big.textSize * 0.8f, big)
        canvas.drawText(look.sub, left, top + big.textSize + 4f * s + sub.textSize * 0.8f, sub)

        val base = w - panel
        val wave = Path().apply {
            moveTo(base + 12f * s, 0f)
            cubicTo(base + 3f * s, 0.171f * h, base + 3f * s, 0.329f * h, base + 12f * s, 0.5f * h)
            cubicTo(base + 21f * s, 0.671f * h, base + 21f * s, 0.829f * h, base + 12f * s, h)
            lineTo(w, h)
            lineTo(w, 0f)
            close()
        }
        canvas.drawPath(wave, fill(ACCENT))
        anchor(canvas, w - 28f * s, h / 2f, 30f * s, ON_ACCENT)
    }

    /** 2×2: the gap, the rope from the first log to the anchor at the right end, the water. */
    private fun drawRope(context: Context, canvas: Canvas, look: WidgetLook, w: Float, h: Float) {
        val s = min(w / 172f, h / 176f)
        val left = 16f * s
        val big = text(context, 800, INK)
        big.textSize = fit(big, listOf(look.big), w - 2 * left, 30f * s)
        val sub = text(context, 500, if (look.accent) ACCENT_TEXT else INK_MUTED)
        sub.textSize = fit(sub, listOf(look.sub), w - 2 * left, 13f * s)
        val top = 18f * s
        canvas.drawText(look.big, left, top + big.textSize * 0.8f, big)
        canvas.drawText(look.sub, left, top + big.textSize + 4f * s + sub.textSize * 0.8f, sub)

        val waterTop = h - 52f * s
        water(canvas, w, h, waterTop, s)

        val y = waterTop - 30f * s
        val knob = 28f * s
        val x0 = left
        val ax = w - left - knob / 2f
        val rail = stroke(RAIL, 2f * s)
        canvas.drawLine(x0, y, ax, y, rail)
        if (look.knots.isNotEmpty()) {
            val first = look.knots.first()
            val span = max(look.ropeEnd - first, 1L).toFloat()
            val start = x0 + 5f * s
            val xs = look.knots.map { t -> min(ax, start + (t - first) / span * (ax - start)) }
            canvas.drawLine(xs.last(), y, ax, y, stroke(ACCENT, 4f * s))
            val dot = fill(INK)
            for (x in xs) canvas.drawCircle(x, y, 5f * s, dot)
        }
        val knobPaint = fill(ACCENT).apply { setShadowLayer(3f * s, 0f, 1f * s, SHADOW) }
        canvas.drawCircle(ax, y, knob / 2f, knobPaint)
        anchor(canvas, ax, y, 16f * s, ON_ACCENT)

        val label = text(context, 700, ON_ACCENT).apply {
            textSize = 12f * s
            letterSpacing = 0.06f
            textAlign = Paint.Align.RIGHT
        }
        canvas.drawText("TAP TO LOG", w - 14f * s, h - 14f * s, label)
    }

    /** Sea glass water from [top] down, with the wave along its top edge. */
    private fun water(canvas: Canvas, w: Float, h: Float, top: Float, k: Float) {
        val path = Path().apply {
            moveTo(0f, top + 10f * k)
            cubicTo(0.10f * w, top + 2f * k, 0.20f * w, top + 2f * k, 0.31f * w, top + 10f * k)
            cubicTo(0.42f * w, top + 18f * k, 0.51f * w, top + 18f * k, 0.62f * w, top + 10f * k)
            cubicTo(0.73f * w, top + 2f * k, 0.82f * w, top + 2f * k, w, top + 9f * k)
            lineTo(w, h)
            lineTo(0f, h)
            close()
        }
        canvas.drawPath(path, fill(ACCENT))
    }

    /** The anchor mark (the app's anchor icon, a 24-unit stroke drawing), [size] wide at (cx, cy). */
    private fun anchor(canvas: Canvas, cx: Float, cy: Float, size: Float, color: Int) {
        val u = size / 24f
        canvas.save()
        canvas.translate(cx - 12f * u, cy - 12f * u)
        canvas.scale(u, u)
        val pen = stroke(color, 2f)
        canvas.drawCircle(12f, 5f, 2.2f, pen)
        canvas.drawLine(12f, 7.2f, 12f, 21f, pen)
        canvas.drawLine(8f, 11f, 16f, 11f, pen)
        val arms = Path().apply {
            moveTo(4.5f, 14.5f)
            cubicTo(5.5f, 18.5f, 8.5f, 21f, 12f, 21f)
            cubicTo(15.5f, 21f, 18.5f, 18.5f, 19.5f, 14.5f)
        }
        canvas.drawPath(arms, pen)
        canvas.restore()
    }

    /** The largest size up to [size] at which every line fits in [width]. */
    private fun fit(paint: Paint, lines: List<String>, width: Float, size: Float): Float {
        var s = size
        while (s > 8f) {
            paint.textSize = s
            if (lines.all { paint.measureText(it) <= width }) return s
            s -= 0.5f
        }
        return s
    }

    private fun text(context: Context, weight: Int, color: Int) = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        typeface = font(context, weight)
        this.color = color
    }

    private fun fill(color: Int) = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        this.color = color
        style = Paint.Style.FILL
    }

    private fun stroke(color: Int, width: Float) = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        this.color = color
        style = Paint.Style.STROKE
        strokeWidth = width
        strokeCap = Paint.Cap.ROUND
        strokeJoin = Paint.Join.ROUND
    }

    /** Hanken Grotesk at [weight], from the app's Flutter assets; the phone's bold if missing. */
    private fun font(context: Context, weight: Int): Typeface = fonts.getOrPut(weight) {
        try {
            Typeface.createFromAsset(
                context.assets,
                "flutter_assets/assets/fonts/HankenGrotesk-$weight.ttf",
            )
        } catch (e: RuntimeException) {
            if (weight >= 700) Typeface.DEFAULT_BOLD else Typeface.DEFAULT
        }
    }

    /** The launcher's widget corner (Android 12 on), else the design's 24 dp. */
    private fun cornerRadiusDp(context: Context, density: Float): Float {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            val px = context.resources.getDimension(android.R.dimen.system_app_widget_background_radius)
            if (px > 0f) return px / density
        }
        return 24f
    }
}
