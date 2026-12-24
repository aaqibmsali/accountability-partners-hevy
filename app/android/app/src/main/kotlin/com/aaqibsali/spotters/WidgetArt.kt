package com.aaqibsali.spotters

import android.content.Context
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Matrix
import android.graphics.Paint
import android.graphics.Typeface
import android.text.Layout
import android.text.StaticLayout
import android.text.TextPaint
import android.text.TextUtils
import androidx.core.graphics.PathParser
import androidx.core.graphics.createBitmap
import org.json.JSONArray
import org.json.JSONObject
import kotlin.math.ceil

/** A drawn part of the widget, and what a screen reader says about it. */
class Picture(val bitmap: Bitmap, val description: String)

/** A streak in the server's answer. */
class SharedStreak(json: JSONObject) {
    val id = json.getInt("id")
    val partner: String = json.getString("partner")
    val state: String = json.getString("state")
    val status: String = json.getString("status")
    val weeks = json.getInt("streak")

    val description = "$partner, ${
        when {
            state == "ended" -> "ended"
            weeks == 0 -> "new"
            else -> "$weeks week streak"
        }
    }, $status"
}

/**
 * Draws the widget. Android ignores an app's own fonts in a widget, so the
 * contents are pictures. All sizes are in dp.
 */
class WidgetArt(
    context: Context,
    private val feed: JSONObject,
    private val width: Float,
    private val height: Float,
) {
    private val metrics = context.resources.displayMetrics
    private val fonts = listOf("Regular", "Medium", "SemiBold", "Bold").associateWith {
        // The same files that Flutter uses.
        Typeface.createFromAsset(context.assets, "flutter_assets/assets/fonts/Figtree-$it.ttf")
    }
    private val fill = Paint(Paint.ANTI_ALIAS_FLAG)
    private lateinit var canvas: Canvas

    private val streaks = feed.getJSONArray("pairs").let { pairs ->
        (0 until pairs.length()).map { SharedStreak(pairs.getJSONObject(it)) }
    }
    private val days = feed.getJSONArray("days").booleans()
    private val trained = days.count { it }
    private val today = feed.getInt("today")
    private val headline: String = feed.getString("headline")
    private val goal = if (feed.isNull("goal")) "–" else feed.getString("goal")
    private val myWeek = "$trained of $goal days, $headline"

    // The square widget: one of these at a time.

    fun faces(): List<Picture> = listOfNotNull(
        streaks.firstOrNull()?.let { top -> picture(top.description) { topStreak(top) } },
        picture(myWeek) { myWeek() },
        if (streaks.size > 1) {
            val shown = streaks.take(4)
            picture(shown.joinToString(". ") { it.description }) { list(shown) }
        } else {
            null
        },
        month(),
    )

    /** The first face needs a streak, and the list more than one. */
    val faceCount = 2 + minOf(streaks.size, 2)

    /** The dots at the right edge that say which face this is. */
    fun pager(count: Int, active: Int): Bitmap = draw(9f, count * 9f - 5f) {
        for (i in 0 until count) {
            circle(2f, i * 9f + 2f, 2f, if (i == active) WHITE else PAGER)
        }
    }

    private fun topStreak(top: SharedStreak) {
        avatar(feed.getString("username"), PADDING + 20f, PADDING + 20f, 40f)
        circle(PADDING + 50f, PADDING + 20f, 22f, PANEL)
        avatar(top.partner, PADDING + 50f, PADDING + 20f, 40f)

        val bottom = height - PADDING
        val status = paragraph(top.status, 13f, width - 2 * PADDING)
        val name = bottom - status.tall - 20f
        paragraph(status, PADDING, bottom - status.tall)
        text(top.partner, PADDING, name + 10f, 15f, WHITE, "SemiBold", width - 2 * PADDING)
        count(top, PADDING, (PADDING + 40f + name) / 2, 32f, flame = 28f, hourglass = 24f, gap = 5f)
    }

    private fun myWeek() {
        val lines = paragraph(headline, 14f, width - 2 * PADDING)
        var y = (height - (54f + 12f + 11f + 12f + lines.tall)) / 2
        progress(PADDING, y + 27f, 40f)
        y += 66f
        dots(PADDING, y + 5.5f, 11f, 5f)
        y += 23f
        paragraph(lines, PADDING, y)
    }

    private fun list(shown: List<SharedStreak>) {
        // Four rows fill the height. Fewer keep the same rhythm from the top.
        val row = 28f
        val step = (height - 2 * PADDING - row) / 3
        val top = (height - row - step * (shown.size - 1)) / 2
        shown.forEachIndexed { index, streak ->
            val y = top + step * index + row / 2
            avatar(streak.partner, PADDING + 14f, y, 28f)
            count(
                streak, width - PADDING - 6f, y, 17f, flame = 18f, hourglass = 16f, gap = 3f,
                alignRight = true,
            )
        }
    }

    private fun month(): Picture {
        val month = feed.getJSONObject("month")
        val trained = month.getJSONArray("trained").integers().toSet()
        val name = month.getString("name")
        val total = "${trained.size} ${if (trained.size == 1) "day" else "days"}"
        return picture("$name, $total") {
            val right = width - PADDING
            text(name, PADDING, PADDING + 9f, 13f, WHITE, "SemiBold")
            text(total, right, PADDING + 9f, 13f, MUTED, alignRight = true)

            val first = month.getInt("firstDay")
            val length = month.getInt("length")
            val now = month.getInt("today")
            val rows = (first + length + 6) / 7
            val column = (width - 2 * PADDING) / 7
            fun x(index: Int) = PADDING + column * (index + 0.5f)
            val letters = height - PADDING - 7f
            // A taller widget spreads the weeks, at most as far apart as the weekdays.
            val step = minOf(column, (letters - 11f - (PADDING + 28f)) / rows)
            val top = PADDING + 28f + (letters - 11f - (PADDING + 28f) - step * rows) / 2 + step / 2
            for (day in 1..length) {
                val index = first + day - 1
                val (cx, cy) = x(index % 7) to top + step * (index / 7)
                when {
                    day in trained -> circle(cx, cy, 4.5f, BLUE)
                    day == now -> ring(cx, cy, 4.5f, 1.5f, BLUE)
                    day < now -> circle(cx, cy, 4.5f, EMPTY)
                    else -> circle(cx, cy, 2f, EMPTY)
                }
            }
            "MTWTFSS".forEachIndexed { index, letter ->
                text("$letter", x(index), letters, 10f, MUTED, centered = true)
            }
        }
    }

    // The wide widget.

    fun medium(): Picture {
        val rows = ((height - 20f) / 42f).toInt().coerceIn(1, 3)
        val shown = streaks.take(rows)
        return picture((listOf(myWeek) + shown.map { it.description }).joinToString(". ")) {
            val lines = paragraph(headline, 14f, 100f)
            var y = (height - (40f + 12f + 10f + 12f + lines.tall)) / 2
            progress(PADDING, y + 20f, 30f)
            dots(PADDING, y + 57f, 10f, 4f)
            paragraph(lines, PADDING, y + 74f)

            val left = PADDING + 112f
            val right = width - PADDING
            y = (height - 42f * shown.size) / 2
            shown.forEachIndexed { index, streak ->
                if (index > 0) rect(left, y - 0.5f, right, y + 0.5f, LINE)
                val middle = y + 21f
                avatar(streak.partner, left + 14f, middle, 28f)
                val start = count(
                    streak, right, middle, 16f, flame = 18f, hourglass = 16f, gap = 3f,
                    alignRight = true,
                )
                text(
                    streak.partner, left + 36f, middle, 14f, WHITE, "Medium", start - 8f - left - 36f,
                )
                y += 42f
            }
        }
    }

    // The large widget. Its parts open different pages, so it says where they are.

    val rowsTop = 219f
    val shownInLarge = streaks.take(((height - rowsTop - 4f) / 46f).toInt().coerceAtLeast(1))
    val rowHeight = ((height - rowsTop - 4f) / shownInLarge.size.coerceAtLeast(1)).coerceAtMost(60f)

    fun large(): Picture = picture(myWeek) {
        val right = width - 16f
        text("Partners", 16f, 28f, 17f, WHITE, "SemiBold")
        text("+ Invite a friend", right, 28f, 15f, LINK, alignRight = true)

        val end = progress(16f, 68f, 30f)
        text(headline, right, 70f, 14f, MUTED, room = right - end - 12f, alignRight = true)

        val dates = feed.getJSONArray("dates").integers()
        val column = (width - 32f) / 7
        dates.forEachIndexed { index, date ->
            val x = 16f + column * (index + 0.5f)
            text(DAYS[index], x, 110f, 12f, MUTED, centered = true)
            if (days[index]) circle(x, 139f, 17f, BLUE_FILL)
            val isToday = index == today
            text(
                "$date", x, 139f, 15f,
                if (isToday && !days[index]) LINK else WHITE,
                if (isToday) "Bold" else "Regular",
                centered = true,
            )
        }
        rect(0f, 172f, width, 173f, LINE)

        text("Your streaks", 16f, 199f, 15f, WHITE, "SemiBold")
        shownInLarge.forEachIndexed { index, streak ->
            val top = rowsTop + rowHeight * index
            val middle = top + rowHeight / 2
            val kept = streak.state == "kept"
            if (kept) rect(0f, top, width, top + rowHeight, DONE_ROW)
            avatar(streak.partner, 34f, middle, 40f)
            val start = count(
                streak, width - 14f, middle, 18f, flame = 20f, hourglass = 17f, gap = 3f,
                alignRight = true,
            )
            val room = start - 12f - 66f
            text(streak.partner, 66f, middle - 10f, 15f, WHITE, "Medium", room)
            val color = when {
                kept -> KEPT_TEXT
                streak.state == "expiring" -> RISK
                else -> MUTED
            }
            text(streak.status, 66f, middle + 10f, 13f, color, room = room)
        }
    }

    // The pieces that they share.

    private fun progress(x: Float, y: Float, size: Float): Float {
        val number = text("$trained", x, y, size, WHITE, "Bold")
        // Both stand on the same line.
        return text(" of $goal days", number, y + baseline(size, "Bold") - baseline(15f), 15f, MUTED)
    }

    private fun dots(x: Float, y: Float, size: Float, gap: Float) = days.forEachIndexed { index, on ->
        val center = x + size / 2 + index * (size + gap)
        when {
            on -> circle(center, y, size / 2, BLUE)
            index == today -> ring(center, y, size / 2, 1.5f, BLUE)
            else -> circle(center, y, size / 2, EMPTY)
        }
    }

    /** Gives the left edge when it is aligned to the right, or else the right one. */
    private fun count(
        streak: SharedStreak,
        x: Float,
        y: Float,
        size: Float,
        flame: Float,
        hourglass: Float,
        gap: Float,
        alignRight: Boolean = false,
    ): Float {
        val word = when {
            streak.state == "ended" -> "Ended"
            streak.weeks == 0 -> "New"
            else -> null
        }
        if (word != null) return text(word, x, y, 14f, MUTED, alignRight = alignRight)
        val number = "${streak.weeks}"
        val expiring = streak.state == "expiring"
        val total = (if (expiring) hourglass + gap else 0f) + flame + gap +
            paint(size, WHITE, "Bold").measureText(number)
        var left = if (alignRight) x - total else x
        val start = left
        if (expiring) {
            icon(HOURGLASS, left, y - hourglass / 2, hourglass, RISK, stroke = 2f)
            left += hourglass + gap
        }
        icon(FLAME, left, y - flame / 2, flame, ORANGE)
        text(number, left + flame + gap, y, size, WHITE, "Bold")
        return if (alignRight) start else start + total
    }

    private fun avatar(name: String, x: Float, y: Float, size: Float) {
        circle(x, y, size / 2, RAISED)
        val letter = name.substring(0, name.offsetByCodePoints(0, minOf(1, name.length)))
        text(letter.uppercase(), x, y, size * 0.42f, WHITE, "SemiBold", centered = true)
    }

    private fun paint(size: Float, color: Int, weight: String = "Regular") =
        TextPaint(Paint.ANTI_ALIAS_FLAG or Paint.SUBPIXEL_TEXT_FLAG).apply {
            typeface = fonts[weight]
            textSize = size
            this.color = color
            fontFeatureSettings = "tnum"
        }

    /** How far below the middle of a line its letters stand. */
    private fun baseline(size: Float, weight: String = "Regular"): Float =
        paint(size, WHITE, weight).fontMetrics.let { -(it.ascent + it.descent) / 2 }

    /** One line, with [y] at its middle. Gives the edge where something can follow. */
    private fun text(
        text: String,
        x: Float,
        y: Float,
        size: Float,
        color: Int,
        weight: String = "Regular",
        room: Float = Float.MAX_VALUE,
        alignRight: Boolean = false,
        centered: Boolean = false,
    ): Float {
        val paint = paint(size, color, weight)
        val shown = TextUtils.ellipsize(text, paint, room, TextUtils.TruncateAt.END).toString()
        val length = paint.measureText(shown)
        val left = when {
            alignRight -> x - length
            centered -> x - length / 2
            else -> x
        }
        canvas.drawText(shown, left, y + baseline(size, weight), paint)
        return if (alignRight) left else left + length
    }

    private fun paragraph(text: String, size: Float, room: Float): StaticLayout {
        // Laid out large, because a layout only has whole numbers for its lines.
        val paint = paint(size * PRECISE, MUTED)
        return StaticLayout.Builder
            .obtain(text, 0, text.length, paint, ceil(room * PRECISE).toInt())
            .setAlignment(Layout.Alignment.ALIGN_NORMAL)
            .setIncludePad(false)
            .setLineSpacing(0f, 1.35f * paint.textSize / (paint.descent() - paint.ascent()))
            .setMaxLines(4)
            .setEllipsize(TextUtils.TruncateAt.END)
            .build()
    }

    private val StaticLayout.tall get() = height / PRECISE

    private fun paragraph(lines: StaticLayout, x: Float, y: Float) {
        canvas.save()
        canvas.translate(x, y)
        canvas.scale(1 / PRECISE, 1 / PRECISE)
        lines.draw(canvas)
        canvas.restore()
    }

    private fun icon(path: String, x: Float, y: Float, size: Float, color: Int, stroke: Float? = null) {
        val shape = PathParser.createPathFromPathData(path)
        shape.transform(
            Matrix().apply {
                setScale(size / 24f, size / 24f)
                postTranslate(x, y)
            },
        )
        canvas.drawPath(
            shape,
            Paint(Paint.ANTI_ALIAS_FLAG).apply {
                this.color = color
                if (stroke != null) {
                    style = Paint.Style.STROKE
                    strokeWidth = stroke * size / 24f
                    strokeCap = Paint.Cap.ROUND
                    strokeJoin = Paint.Join.ROUND
                }
            },
        )
    }

    private fun circle(x: Float, y: Float, radius: Float, color: Int) {
        fill.color = color
        canvas.drawCircle(x, y, radius, fill)
    }

    private fun ring(x: Float, y: Float, radius: Float, line: Float, color: Int) = canvas.drawCircle(
        x,
        y,
        radius - line / 2,
        Paint(Paint.ANTI_ALIAS_FLAG).apply {
            this.color = color
            style = Paint.Style.STROKE
            strokeWidth = line
        },
    )

    private fun rect(left: Float, top: Float, right: Float, bottom: Float, color: Int) {
        fill.color = color
        canvas.drawRect(left, top, right, bottom, fill)
    }

    private fun picture(description: String, contents: () -> Unit) =
        Picture(draw(width, height, contents), description)

    private fun draw(width: Float, height: Float, contents: () -> Unit): Bitmap {
        val scale = metrics.density
        val bitmap = createBitmap(ceil(width * scale).toInt(), ceil(height * scale).toInt())
        bitmap.density = metrics.densityDpi
        canvas = Canvas(bitmap)
        canvas.scale(scale, scale)
        contents()
        return bitmap
    }

    private fun JSONArray.booleans() = (0 until length()).map(::getBoolean)

    private fun JSONArray.integers() = (0 until length()).map(::getInt)

    private companion object {
        const val PADDING = 14f
        const val PRECISE = 8f

        const val WHITE = 0xFFFFFFFF.toInt()
        const val PANEL = 0xFF1B1B1D.toInt()
        const val RAISED = 0xFF2A2A2D.toInt()
        const val LINE = 0x17FFFFFF
        const val MUTED = 0xFF9B9BA1.toInt()
        const val EMPTY = 0xFF48484C.toInt()
        const val PAGER = 0xFF6A6A70.toInt()
        const val BLUE = 0xFF008AFF.toInt()
        const val BLUE_FILL = 0xFF0074D9.toInt()
        const val LINK = 0xFF3DA5FF.toInt()
        const val ORANGE = 0xFFFF7A1A.toInt()
        const val RISK = 0xFFFF9F45.toInt()
        const val DONE_ROW = 0xFF153009.toInt()
        const val KEPT_TEXT = 0xFFB4C4AC.toInt()

        const val FLAME = "M12 2c1 4 6 6.5 6 12a6 6 0 0 1-12 0c0-2.2 1-3.8 2.2-5 .3 1.6 1 2.6 2 3" +
            "C10 8.5 10.5 5 12 2Z"
        const val HOURGLASS = "M6 3h12M6 21h12M8 3v4l4 5 4-5V3M8 21v-4l4-5 4 5v4"

        val DAYS = listOf("Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun")
    }
}
