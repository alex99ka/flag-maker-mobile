package com.alex99ka.flagmaker

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.net.Uri
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetProvider
import org.json.JSONObject

// Home screen widgets. The app writes their data (lib/core/home_widgets.dart)
// whenever it runs; a tap opens the app with flagmakermobile://<action>.

private fun open(context: Context, action: String) =
    HomeWidgetLaunchIntent.getActivity(context, MainActivity::class.java, Uri.parse("flagmakermobile://$action"))

private fun summary(data: SharedPreferences) =
    runCatching { JSONObject(data.getString("summary", null) ?: "{}") }.getOrDefault(JSONObject())

/** How many flag requests are open in the CRM, and the newest few. */
class SummaryWidget : HomeWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray, data: SharedPreferences) {
        val json = summary(data)
        val open = json.optInt("open", 0)
        val titles = json.optJSONArray("titles")
        val lines = if (titles == null) emptyList() else (0 until titles.length()).map { "• " + titles.getString(it) }
        for (id in ids) {
            val views = RemoteViews(context.packageName, R.layout.widget_summary).apply {
                setTextViewText(R.id.title, when (open) { 0 -> "אין בקשות דגל פתוחות"; 1 -> "בקשת דגל אחת פתוחה"; else -> "$open בקשות דגל פתוחות" })
                setTextViewText(R.id.body, lines.joinToString("\n"))
                setOnClickPendingIntent(R.id.root, open(context, "open"))
            }
            manager.updateAppWidget(id, views)
        }
    }
}

/** One tap to the newest request's design (the list is newest first). */
class QuickAddWidget : HomeWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray, data: SharedPreferences) {
        val newest = summary(data).optJSONArray("titles")?.optString(0)?.takeIf { it.isNotEmpty() }
        for (id in ids) {
            val views = RemoteViews(context.packageName, R.layout.widget_quick_add).apply {
                setTextViewText(R.id.label, if (newest == null) "🎤 מייקר דגלים" else "🎤 $newest")
                setOnClickPendingIntent(R.id.root, open(context, if (newest == null) "open" else "last"))
            }
            manager.updateAppWidget(id, views)
        }
    }
}
