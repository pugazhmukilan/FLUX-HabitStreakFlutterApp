package com.example.track

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.RectF
import android.graphics.Typeface
import android.net.Uri
import android.text.SpannableString
import android.text.style.StrikethroughSpan
import android.view.View
import android.widget.RemoteViews
import androidx.core.content.ContextCompat
import es.antonborri.home_widget.HomeWidgetBackgroundIntent
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetPlugin
import es.antonborri.home_widget.HomeWidgetProvider
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.time.LocalDate
import java.util.UUID

abstract class FluxBaseWidgetProvider : HomeWidgetProvider() {
    protected abstract val layoutId: Int
    protected abstract val mode: WidgetMode

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) {
        val source = widgetData.getString("flux_snapshot", null)
        val snapshot = source?.let { runCatching { JSONObject(it) }.getOrNull() }
        if (snapshot == null) {
            val launch = HomeWidgetLaunchIntent.getActivity(context, MainActivity::class.java)
            appWidgetIds.forEach { id ->
                val views = RemoteViews(context.packageName, layoutId)
                val statusId = if (mode == WidgetMode.PROGRESS) {
                    R.id.progress_status
                } else {
                    R.id.widget_status
                }
                views.setTextViewText(statusId, "Open FLUX to get started")
                views.setViewVisibility(statusId, View.VISIBLE)
                views.setOnClickPendingIntent(R.id.widget_root, launch)
                if (mode == WidgetMode.PROGRESS) {
                    views.setViewVisibility(R.id.progress_ring, View.GONE)
                } else {
                    views.setViewVisibility(R.id.widget_row_1, View.GONE)
                    views.setViewVisibility(R.id.widget_row_2, View.GONE)
                    views.setViewVisibility(R.id.widget_row_3, View.GONE)
                    if (mode == WidgetMode.HEATMAP) {
                        views.setViewVisibility(R.id.widget_row_4, View.GONE)
                        views.setViewVisibility(R.id.widget_heatmap, View.GONE)
                    }
                }
                appWidgetManager.updateAppWidget(id, views)
            }
            return
        }
        val isCurrentDay = snapshot.optString("date") == LocalDate.now().toString()
        if (!isCurrentDay) {
            val refresh = HomeWidgetBackgroundIntent.getBroadcast(
                context,
                Uri.parse("flux://refresh"),
            )
            val currentDate = LocalDate.now().toString()
            if (widgetData.getString("flux_refresh_requested_date", null) != currentDate) {
                widgetData.edit().putString("flux_refresh_requested_date", currentDate).apply()
                refresh.send()
            }
            appWidgetIds.forEach { id ->
                val views = RemoteViews(context.packageName, layoutId)
                val launch = HomeWidgetLaunchIntent.getActivity(
                    context,
                    MainActivity::class.java,
                )
                views.setTextViewText(
                    if (mode == WidgetMode.PROGRESS) R.id.progress_status else R.id.widget_status,
                    "Refreshing today's habits…",
                )
                views.setOnClickPendingIntent(R.id.widget_root, launch)
                appWidgetManager.updateAppWidget(id, views)
            }
            return
        }

        appWidgetIds.forEach { id ->
            val views = RemoteViews(context.packageName, layoutId)
            render(context, views, snapshot, widgetData)
            appWidgetManager.updateAppWidget(id, views)
        }
    }

    override fun onReceive(context: Context, intent: Intent) {
        super.onReceive(context, intent)
        when (intent.action) {
            Intent.ACTION_DATE_CHANGED,
            Intent.ACTION_TIME_CHANGED,
            Intent.ACTION_TIMEZONE_CHANGED,
            Intent.ACTION_BOOT_COMPLETED,
            -> {
                val manager = AppWidgetManager.getInstance(context)
                val ids = manager.getAppWidgetIds(
                    android.content.ComponentName(context, javaClass),
                )
                onUpdate(context, manager, ids, HomeWidgetPlugin.getData(context))
                HomeWidgetBackgroundIntent.getBroadcast(
                    context,
                    Uri.parse("flux://refresh"),
                ).send()
            }
        }
    }

    private fun render(
        context: Context,
        views: RemoteViews,
        snapshot: JSONObject,
        widgetData: SharedPreferences,
    ) {
        val launch = HomeWidgetLaunchIntent.getActivity(context, MainActivity::class.java)
        views.setOnClickPendingIntent(R.id.widget_root, launch)
        views.setViewVisibility(R.id.widget_status, View.GONE)

        val habits = snapshot.optJSONArray("habits") ?: JSONArray()
        val done = snapshot.optInt("doneCount")
        val total = snapshot.optInt("totalCount")
        val countText = "$done of $total done"
        val hasHabits = snapshot.optBoolean("hasHabits")
        val hasScheduled = snapshot.optBoolean("hasScheduledHabits")

        when (mode) {
            WidgetMode.PROGRESS -> {
                val bitmap = progressBitmap(context, done, total)
                views.setImageViewBitmap(R.id.progress_ring, bitmap)
                val status = when {
                    !hasHabits -> "Add your first habit"
                    !hasScheduled -> "◌ Rest day"
                    else -> "🔥 ${snapshot.optInt("bestStreak")}"
                }
                views.setTextViewText(R.id.progress_status, status)
                views.setOnClickPendingIntent(R.id.progress_status, launch)
            }
            else -> {
                views.setTextViewText(
                    R.id.widget_heading,
                    if (mode == WidgetMode.LIST) "Today" else "FLUX",
                )
                views.setTextViewText(R.id.widget_progress, countText)
                views.setOnClickPendingIntent(R.id.widget_heading, launch)
                views.setOnClickPendingIntent(R.id.widget_progress, launch)

                if (mode == WidgetMode.HEATMAP) {
                    val imagePath = widgetData.getString("flux_heatmap", null)
                    val renderedDate = widgetData.getString("flux_heatmap_rendered_date", null)
                    val heatmap = if (renderedDate == LocalDate.now().toString() &&
                        imagePath != null && File(imagePath).exists()
                    ) {
                        android.graphics.BitmapFactory.decodeFile(imagePath)
                    } else {
                        heatmapBitmap(snapshot.optJSONArray("heatmapColors"))
                    }
                    views.setImageViewBitmap(R.id.widget_heatmap, heatmap)
                    views.setOnClickPendingIntent(R.id.widget_heatmap, launch)
                }
                renderRows(context, views, habits, hasHabits, hasScheduled, launch)
            }
        }
    }

    private fun renderRows(
        context: Context,
        views: RemoteViews,
        habits: JSONArray,
        hasHabits: Boolean,
        hasScheduled: Boolean,
        launch: android.app.PendingIntent,
    ) {
        val rowCount = if (mode == WidgetMode.HEATMAP) 4 else 3
        val capacity = if (habits.length() > rowCount) rowCount - 1 else rowCount
        val rows = listOf(
            RowIds(R.id.widget_row_1, R.id.widget_check_1, R.id.widget_name_1, R.id.widget_streak_1),
            RowIds(R.id.widget_row_2, R.id.widget_check_2, R.id.widget_name_2, R.id.widget_streak_2),
            RowIds(R.id.widget_row_3, R.id.widget_check_3, R.id.widget_name_3, R.id.widget_streak_3),
            RowIds(R.id.widget_row_4, R.id.widget_check_4, R.id.widget_name_4, R.id.widget_streak_4),
        )
        val status = when {
            !hasHabits -> "Add your first habit"
            !hasScheduled -> "◌ Rest day"
            else -> null
        }
        if (status != null) {
            views.setTextViewText(R.id.widget_status, status)
            views.setViewVisibility(R.id.widget_status, View.VISIBLE)
        }
        for (index in 0 until rowCount) {
            val ids = rows[index]
            when {
                index < capacity && index < habits.length() -> {
                    val habit = habits.optJSONObject(index)
                    if (habit == null) {
                        views.setViewVisibility(ids.row, View.GONE)
                        continue
                    }
                    val id = habit.optString("id")
                    val name = habit.optString("name")
                    val count = habit.optInt("count")
                    val target = habit.optInt("target", 1)
                    val complete = target > 0 && count >= target
                    val recurring = target > 1
                    val text = when {
                        complete -> "✓"
                        recurring -> "$count/$target"
                        else -> "○"
                    }
                    views.setViewVisibility(ids.row, View.VISIBLE)
                    views.setTextViewText(ids.check, text)
                    views.setTextColor(
                        ids.check,
                        ContextCompat.getColor(context, if (complete) R.color.widget_accent else R.color.widget_muted),
                    )
                    val nameText = if (complete) {
                        SpannableString(name).apply {
                            setSpan(StrikethroughSpan(), 0, length, 0)
                        }
                    } else {
                        name
                    }
                    views.setTextViewText(ids.name, nameText)
                    views.setTextColor(
                        ids.name,
                        ContextCompat.getColor(context, if (complete) R.color.widget_muted else R.color.widget_text),
                    )
                    views.setTextViewText(ids.streak, "🔥 ${habit.optInt("streak")}")
                    val completion = HomeWidgetBackgroundIntent.getBroadcast(
                        context,
                        Uri.parse(
                            "flux://complete?habitId=$id&actionId=${UUID.randomUUID().toString().replace("-", "")}",
                        ),
                    )
                    val openHabit = HomeWidgetLaunchIntent.getActivity(
                        context,
                        MainActivity::class.java,
                    )
                    views.setOnClickPendingIntent(ids.check, completion)
                    views.setOnClickPendingIntent(ids.name, openHabit)
                }
                habits.length() > rowCount && index == rowCount - 1 -> {
                    views.setViewVisibility(ids.row, View.VISIBLE)
                    views.setViewVisibility(ids.check, View.GONE)
                    views.setViewVisibility(ids.streak, View.GONE)
                    views.setTextViewText(ids.name, "+${habits.length() - capacity} more")
                    views.setTextColor(ids.name, ContextCompat.getColor(context, R.color.widget_accent))
                    views.setOnClickPendingIntent(ids.name, launch)
                }
                else -> views.setViewVisibility(ids.row, View.GONE)
            }
        }
    }

    private fun progressBitmap(context: Context, done: Int, total: Int): Bitmap {
        val size = 180
        val bitmap = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)
        val stroke = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.STROKE
            strokeWidth = 12f
            strokeCap = Paint.Cap.ROUND
        }
        val bounds = RectF(14f, 14f, size - 14f, size - 14f)
        stroke.color = ContextCompat.getColor(context, R.color.widget_muted) and 0x44FFFFFF
        canvas.drawArc(bounds, -90f, 360f, false, stroke)
        if (total > 0) {
            stroke.color = ContextCompat.getColor(context, R.color.widget_accent)
            canvas.drawArc(bounds, -90f, 360f * done.coerceAtMost(total) / total, false, stroke)
        }
        val text = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = ContextCompat.getColor(context, R.color.widget_text)
            textSize = 42f
            typeface = Typeface.create(Typeface.DEFAULT, Typeface.BOLD)
            textAlign = Paint.Align.CENTER
        }
        canvas.drawText(if (total > 0 && done >= total) "✓" else "$done/$total", size / 2f, size / 2f + 14f, text)
        return bitmap
    }

    private fun heatmapBitmap(colors: JSONArray?): Bitmap {
        val cell = 18
        val gap = 5
        val bitmap = Bitmap.createBitmap(13 * (cell + gap), 7 * (cell + gap), Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)
        val paint = Paint(Paint.ANTI_ALIAS_FLAG)
        for (index in 0 until 91) {
            paint.color = colors?.optInt(index, 0xFFE8F5E8.toInt()) ?: 0xFFE8F5E8.toInt()
            val column = index / 7
            val row = index % 7
            val left = (column * (cell + gap)).toFloat()
            val top = (row * (cell + gap)).toFloat()
            canvas.drawRoundRect(
                RectF(left, top, left + cell, top + cell),
                4f,
                4f,
                paint,
            )
        }
        return bitmap
    }

    private data class RowIds(
        val row: Int,
        val check: Int,
        val name: Int,
        val streak: Int,
    )
}

enum class WidgetMode {
    PROGRESS,
    LIST,
    HEATMAP,
}

class FluxProgressWidgetProvider : FluxBaseWidgetProvider() {
    override val layoutId = R.layout.widget_progress
    override val mode = WidgetMode.PROGRESS
}

class FluxListWidgetProvider : FluxBaseWidgetProvider() {
    override val layoutId = R.layout.widget_list
    override val mode = WidgetMode.LIST
}

class FluxHeatmapWidgetProvider : FluxBaseWidgetProvider() {
    override val layoutId = R.layout.widget_heatmap
    override val mode = WidgetMode.HEATMAP
}
