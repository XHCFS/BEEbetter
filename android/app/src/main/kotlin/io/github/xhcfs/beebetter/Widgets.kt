package io.github.xhcfs.beebetter

import android.app.AlarmManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.widget.RemoteViews
import java.util.Calendar
import java.util.Date
import java.util.Locale

/** What a tap on a widget asks the app for. */
object Ask {
    // not exported, so an intent that names it can only come from this app
    private const val DOOR = "io.github.xhcfs.beebetter.FromWidget"

    fun open(context: Context, what: String): PendingIntent = PendingIntent.getActivity(
        context,
        0,
        Intent(what).setClassName(context, DOOR)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP),
        PendingIntent.FLAG_IMMUTABLE,
    )

    /** What [intent] asks for, null when it is no tap on a widget. Opening the app from the recent ones is not a new tap. */
    fun by(intent: Intent) = intent.action.takeIf {
        intent.component?.className == DOOR && intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY == 0
    }
}

/** A widget that always looks the same and does one thing. */
abstract class StillWidget(private val layout: Int, private val what: String) : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) = manager.updateAppWidget(
        ids,
        RemoteViews(context.packageName, layout).apply { setOnClickPendingIntent(android.R.id.background, Ask.open(context, what)) },
    )
}

class RecordWidget : StillWidget(R.layout.widget_record, "record")

class WriteWidget : StillWidget(R.layout.widget_write, "write")

/** Shows the prompt of the day. The app leaves the ones of the coming days here, so it changes without being opened. */
class PromptWidget : AppWidgetProvider() {
    override fun onReceive(context: Context, intent: Intent) = show(context)

    companion object {
        private const val REST = "rest"

        private fun kept(context: Context) = context.getSharedPreferences("widget", Context.MODE_PRIVATE)

        /** Keeps a text for each of [days], written like 2026-12-31, and one for the [rest]. */
        fun keep(context: Context, days: Map<String, String>, rest: String) {
            kept(context).edit().clear().putString(REST, rest).apply { for ((day, text) in days) putString(day, text) }.apply()
            show(context)
        }

        private fun show(context: Context) {
            val manager = AppWidgetManager.getInstance(context)
            val ids = manager.getAppWidgetIds(ComponentName(context, PromptWidget::class.java))
            if (ids.isEmpty()) return
            val kept = kept(context)
            val text = kept.getString("%tF".format(Locale.US, Date()), null) ?: kept.getString(REST, null)
            manager.updateAppWidget(ids, RemoteViews(context.packageName, R.layout.widget_prompt).apply {
                if (text != null) setTextViewText(R.id.text, text)
                setOnClickPendingIntent(android.R.id.background, Ask.open(context, "prompt"))
                setOnClickPendingIntent(R.id.write, Ask.open(context, "prompt"))
                setOnClickPendingIntent(R.id.speak, Ask.open(context, "speak"))
            })
            // not worth waking the phone for, it is in time when somebody looks
            val midnight = Calendar.getInstance().apply {
                add(Calendar.DATE, 1)
                for (part in intArrayOf(Calendar.HOUR_OF_DAY, Calendar.MINUTE, Calendar.SECOND, Calendar.MILLISECOND)) set(part, 0)
            }
            context.getSystemService(AlarmManager::class.java).setWindow(
                AlarmManager.RTC,
                midnight.timeInMillis,
                10 * 60_000L,
                PendingIntent.getBroadcast(context, 0, Intent(context, PromptWidget::class.java), PendingIntent.FLAG_IMMUTABLE),
            )
        }
    }
}
