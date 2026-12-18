package com.example.track

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.net.Uri
import android.text.SpannableString
import android.text.style.StrikethroughSpan
import android.util.TypedValue
import android.view.View
import android.widget.RemoteViews
import android.widget.RemoteViewsService
import androidx.core.content.ContextCompat
import es.antonborri.home_widget.HomeWidgetBackgroundIntent
import es.antonborri.home_widget.HomeWidgetBackgroundReceiver
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetPlugin
import es.antonborri.home_widget.HomeWidgetProvider
import org.json.JSONArray
import org.json.JSONObject
import java.time.LocalDate
import java.util.UUID

private const val HOME_WIDGET_PREFERENCES = "HomeWidgetPreferences"
private const val SNAPSHOT_KEY = "flux_snapshot"
private const val ITEM_OPERATION = "flux_widget_operation"
private const val ITEM_HABIT_ID = "flux_widget_habit_id"
private const val ITEM_POSITION = "flux_widget_position"
private const val SCROLL_POSITION_PREFIX = "flux_widget_scroll_position_"
private const val OPERATION_COMPLETE = "complete"
private const val OPERATION_OPEN = "open"

abstract class FluxBaseWidgetProvider : HomeWidgetProvider() {
    protected abstract val layoutId: Int

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) {
        updateWidgets(
            context,
            appWidgetManager,
            appWidgetIds,
            widgetData,
            requestRefreshForStaleSnapshot = true,
        )
    }

    private fun updateWidgets(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
        requestRefreshForStaleSnapshot: Boolean,
    ) {
        val snapshot = widgetData.getString(SNAPSHOT_KEY, null)
            ?.let { runCatching { JSONObject(it) }.getOrNull() }
        val today = LocalDate.now().toString()
        val stale = snapshot != null && snapshot.optString("date") != today
        val isDark = snapshot?.optBoolean("isDark", true) ?: true
        val textColor = ContextCompat.getColor(
            context,
            if (isDark) R.color.widget_app_dark_text else R.color.widget_app_light_text,
        )
        val mutedColor = ContextCompat.getColor(
            context,
            if (isDark) R.color.widget_app_dark_muted else R.color.widget_app_light_muted,
        )

        if (stale && requestRefreshForStaleSnapshot) {
            val requestedDate = widgetData.getString("flux_refresh_requested_date", null)
            if (requestedDate != today) {
                widgetData.edit().putString("flux_refresh_requested_date", today).apply()
                HomeWidgetBackgroundIntent.getBroadcast(
                    context,
                    Uri.parse("flux://refresh"),
                ).send()
            }
        }

        appWidgetIds.forEach { widgetId ->
            val views = RemoteViews(context.packageName, layoutId)
            views.setInt(
                R.id.widget_root,
                "setBackgroundResource",
                if (isDark) {
                    R.drawable.flux_widget_background_dark
                } else {
                    R.drawable.flux_widget_background_light
                },
            )
            val launchIntent = HomeWidgetLaunchIntent.getActivity(
                context,
                MainActivity::class.java,
            )
            val status = when {
                snapshot == null -> "Open FLUX to get started"
                stale -> "Refreshing today's habits…"
                !snapshot.optBoolean("hasHabits") ->
                    context.getString(R.string.widget_status_no_habits)
                !snapshot.optBoolean("hasScheduledHabits") -> "◌ Rest day"
                else -> ""
            }
            if (snapshot != null) {
                views.setTextViewText(
                    R.id.widget_progress,
                    "${snapshot.optInt("doneCount")} of " +
                        "${snapshot.optInt("totalCount")} done",
                )
            }
            views.setTextColor(R.id.widget_heading, mutedColor)
            views.setTextColor(R.id.widget_progress, mutedColor)
            views.setTextColor(R.id.widget_status, mutedColor)
            val listIntent = Intent(context, FluxWidgetRemoteViewsService::class.java).apply {
                putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, widgetId)
                data = Uri.parse("flux-widget://list/$widgetId")
            }
            views.setRemoteAdapter(R.id.widget_list, listIntent)
            views.setEmptyView(R.id.widget_list, R.id.widget_status)
            views.setTextViewText(R.id.widget_status, status)
            views.setViewVisibility(
                R.id.widget_status,
                if (status.isEmpty()) View.GONE else View.VISIBLE,
            )
            views.setPendingIntentTemplate(
                R.id.widget_list,
                createMutableItemTemplate(context, widgetId),
            )
            val scrollPositionKey = "$SCROLL_POSITION_PREFIX$widgetId"
            val scrollPosition = widgetData.getInt(scrollPositionKey, -1)
            if (scrollPosition >= 0) {
                views.setScrollPosition(R.id.widget_list, scrollPosition)
                widgetData.edit().remove(scrollPositionKey).apply()
            }
            views.setOnClickPendingIntent(R.id.widget_heading, launchIntent)
            views.setOnClickPendingIntent(R.id.widget_progress, launchIntent)
            views.setOnClickPendingIntent(R.id.widget_root, launchIntent)

            appWidgetManager.updateAppWidget(widgetId, views)
            appWidgetManager.notifyAppWidgetViewDataChanged(widgetId, R.id.widget_list)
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
                updateWidgets(
                    context,
                    manager,
                    ids,
                    HomeWidgetPlugin.getData(context),
                    requestRefreshForStaleSnapshot = false,
                )
                HomeWidgetBackgroundIntent.getBroadcast(
                    context,
                    Uri.parse("flux://refresh"),
                ).send()
            }
        }
    }

    private fun createMutableItemTemplate(context: Context, widgetId: Int): PendingIntent {
        val flags = PendingIntent.FLAG_UPDATE_CURRENT or
            if (android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.S) {
                PendingIntent.FLAG_MUTABLE
            } else {
                0
            }
        val intent = Intent(context, FluxWidgetItemReceiver::class.java).apply {
            action = "com.example.track.action.WIDGET_ITEM"
            putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, widgetId)
        }
        return PendingIntent.getBroadcast(context, widgetId, intent, flags)
    }
}

class FluxListWidgetProvider : FluxBaseWidgetProvider() {
    override val layoutId = R.layout.widget_list
}

class FluxWidgetRemoteViewsService : RemoteViewsService() {
    override fun onGetViewFactory(intent: Intent): RemoteViewsFactory =
        FluxWidgetRemoteViewsFactory(applicationContext)
}

private class FluxWidgetRemoteViewsFactory(
    private val context: Context,
) : RemoteViewsService.RemoteViewsFactory {
    private var habits: List<WidgetHabit> = emptyList()
    private var isDark = true

    override fun onCreate() = Unit

    override fun onDataSetChanged() {
        val preferences = context.getSharedPreferences(
            HOME_WIDGET_PREFERENCES,
            Context.MODE_PRIVATE,
        )
        val source = preferences.getString(SNAPSHOT_KEY, null)
        val snapshot = source?.let { runCatching { JSONObject(it) }.getOrNull() }
        isDark = snapshot?.optBoolean("isDark", true) ?: true
        if (snapshot == null || snapshot.optString("date") != LocalDate.now().toString()) {
            habits = emptyList()
            return
        }
        val jsonHabits = snapshot.optJSONArray("habits") ?: JSONArray()
        habits = buildList {
            for (index in 0 until jsonHabits.length()) {
                val habit = jsonHabits.optJSONObject(index) ?: continue
                val habitId = habit.optString("id")
                if (habitId.isBlank()) continue
                add(
                    WidgetHabit(
                        id = habitId,
                        name = habit.optString("name"),
                        count = habit.optInt("count"),
                        target = habit.optInt("target", 1),
                        streak = habit.optInt("streak"),
                    ),
                )
            }
        }
    }

    override fun onDestroy() {
        habits = emptyList()
    }

    override fun getCount(): Int = habits.size

    override fun getViewAt(position: Int): RemoteViews? {
        val habit = habits.getOrNull(position) ?: return null
        val views = RemoteViews(context.packageName, R.layout.widget_habit_row)
        val complete = habit.target > 0 && habit.count >= habit.target
        val recurring = habit.target > 1 && !complete
        val textColor = ContextCompat.getColor(
            context,
            if (isDark) R.color.widget_app_dark_text else R.color.widget_app_light_text,
        )
        val mutedColor = ContextCompat.getColor(
            context,
            if (isDark) R.color.widget_app_dark_muted else R.color.widget_app_light_muted,
        )
        if (recurring) {
            views.setViewVisibility(R.id.widget_checkbox_icon, View.GONE)
            views.setViewVisibility(R.id.widget_checkbox_count, View.VISIBLE)
            views.setTextViewText(
                R.id.widget_checkbox_count,
                "${habit.count}/${habit.target}",
            )
            views.setTextViewTextSize(
                R.id.widget_checkbox_count,
                TypedValue.COMPLEX_UNIT_SP,
                12f,
            )
            views.setTextColor(
                R.id.widget_checkbox_count,
                mutedColor,
            )
        } else {
            views.setViewVisibility(R.id.widget_checkbox_icon, View.VISIBLE)
            views.setViewVisibility(R.id.widget_checkbox_count, View.GONE)
            views.setImageViewResource(
                R.id.widget_checkbox_icon,
                if (complete) {
                    R.drawable.widget_check_circle
                } else if (isDark) {
                    R.drawable.widget_circle_outline_dark
                } else {
                    R.drawable.widget_circle_outline_light
                },
            )
        }
        val name = if (complete) {
            SpannableString(habit.name).apply {
                setSpan(StrikethroughSpan(), 0, length, 0)
            }
        } else {
            habit.name
        }
        views.setTextViewText(R.id.widget_habit_name, name)
        views.setTextColor(
            R.id.widget_habit_name,
            if (complete) mutedColor else textColor,
        )
        views.setTextViewText(R.id.widget_streak, habit.streak.toString())
        views.setTextColor(R.id.widget_streak, mutedColor)
        views.setOnClickFillInIntent(
            R.id.widget_checkbox,
            Intent().putExtra(ITEM_OPERATION, OPERATION_COMPLETE)
                .putExtra(ITEM_HABIT_ID, habit.id)
                .putExtra(ITEM_POSITION, position),
        )
        views.setOnClickFillInIntent(
            R.id.widget_habit_name,
            Intent().putExtra(ITEM_OPERATION, OPERATION_OPEN),
        )
        return views
    }

    override fun getLoadingView(): RemoteViews? = null

    override fun getViewTypeCount(): Int = 1

    override fun getItemId(position: Int): Long {
        val id = habits.getOrNull(position)?.id ?: return position.toLong()
        return runCatching { java.lang.Long.parseUnsignedLong(id.takeLast(16), 16) }
            .getOrElse { id.hashCode().toLong() }
    }

    override fun hasStableIds(): Boolean = true
}

private data class WidgetHabit(
    val id: String,
    val name: String,
    val count: Int,
    val target: Int,
    val streak: Int,
)

class FluxWidgetItemReceiver : android.content.BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        when (intent.getStringExtra(ITEM_OPERATION)) {
            OPERATION_COMPLETE -> {
                val habitId = intent.getStringExtra(ITEM_HABIT_ID) ?: return
                val widgetId = intent.getIntExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, -1)
                val position = intent.getIntExtra(ITEM_POSITION, -1)
                if (widgetId >= 0 && position >= 0) {
                    context.getSharedPreferences(
                        HOME_WIDGET_PREFERENCES,
                        Context.MODE_PRIVATE,
                    ).edit()
                        .putInt("$SCROLL_POSITION_PREFIX$widgetId", position)
                        .apply()
                }
                val actionId = UUID.randomUUID().toString().replace("-", "")
                val uri = Uri.Builder()
                    .scheme("flux")
                    .authority("complete")
                    .appendQueryParameter("habitId", habitId)
                    .appendQueryParameter("actionId", actionId)
                    .build()
                context.sendBroadcast(
                    Intent(context, HomeWidgetBackgroundReceiver::class.java).apply {
                        action = "es.antonborri.home_widget.action.BACKGROUND"
                        data = uri
                    },
                )
            }
            OPERATION_OPEN -> HomeWidgetLaunchIntent.getActivity(
                context,
                MainActivity::class.java,
            ).send()
        }
    }
}
