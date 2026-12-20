// The home screen widget (ADR 0030): one widget, three sizes (1×1, 2×1, 2×2), drawn as one picture
// (WidgetArt) from the plan the app last handed over (WidgetChannel, WidgetPlan). A tap anywhere
// opens Log food through ShortcutActivity, which hands /add to the running app without restarting it.
//
// While a get-ready checklist runs (ADR 0031), it shows that instead (WidgetReady), ticks every
// minute, and a tap opens the checklist. The alarm code redraws it at each step.
//
// It redraws when a plan arrives, when it's resized, after a reboot or an app update
// (RearmReceiver), and on an alarm that doesn't wake the phone, every 5 minutes or at the next
// phase if that's sooner, while a widget is on the home screen. A sleeping phone isn't woken for
// it, so the gap is right as soon as the screen is on.

package build.didi.ankr

import android.app.AlarmManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.os.Bundle
import android.os.SystemClock
import android.widget.RemoteViews

class AnkrWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        draw(context, manager, ids)
        scheduleTick(context)
    }

    override fun onAppWidgetOptionsChanged(
        context: Context,
        manager: AppWidgetManager,
        id: Int,
        options: Bundle,
    ) {
        draw(context, manager, intArrayOf(id))
    }

    override fun onEnabled(context: Context) {
        scheduleTick(context)
    }

    override fun onDisabled(context: Context) {
        cancelTick(context)
    }

    override fun onReceive(context: Context, intent: Intent) {
        super.onReceive(context, intent)
        if (intent.action == ACTION_TICK) refreshAll(context)
    }

    companion object {
        private const val ACTION_TICK = "build.didi.ankr.WIDGET_TICK"
        private const val PREFS = "ankr_widget"
        private const val KEY_PLAN = "plan"
        private const val TICK_MS = 5 * 60_000L
        private const val READY_TICK_MS = 60_000L
        private const val MIN_WAIT_MS = 30_000L

        /** Keeps the app's plan (null: forget it, as on sign-out) and redraws. */
        @JvmStatic
        fun savePlan(context: Context, text: String?) {
            val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit()
            if (text == null) prefs.remove(KEY_PLAN) else prefs.putString(KEY_PLAN, text)
            prefs.apply()
            refreshAll(context)
        }

        /** Redraws every Ankr widget on the home screen, and keeps the tick going while any is. */
        @JvmStatic
        fun refreshAll(context: Context) {
            val manager = AppWidgetManager.getInstance(context)
            val ids = manager.getAppWidgetIds(ComponentName(context, AnkrWidget::class.java))
            if (ids.isEmpty()) {
                cancelTick(context)
                return
            }
            draw(context, manager, ids)
            scheduleTick(context)
        }

        private fun plan(context: Context): WidgetPlan =
            context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
                .getString(KEY_PLAN, null)
                ?.let { WidgetPlan.parse(it) }
                ?: WidgetPlan.EMPTY

        private fun draw(context: Context, manager: AppWidgetManager, ids: IntArray) {
            val now = System.currentTimeMillis()
            val look = plan(context).lookAt(now)
            val ready = ReadyLook.at(context, now)
            val density = context.resources.displayMetrics.density
            for (id in ids) {
                val options = manager.getAppWidgetOptions(id)
                // Portrait size: the narrowest width and the tallest height the launcher gives.
                var width = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH)
                var height = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT)
                if (width <= 0 || height <= 0) {
                    width = 170
                    height = 170
                }
                val views = RemoteViews(context.packageName, R.layout.ankr_widget)
                if (ready != null) {
                    views.setImageViewBitmap(
                        R.id.widget_art,
                        WidgetArt.drawReady(context, ready, width, height, density),
                    )
                    views.setContentDescription(
                        R.id.widget_art,
                        "Ankr: getting ready, ${ready.number} ${ready.unit}, ${ready.pace}. " +
                            "Now: ${ready.now}. Tap to open the checklist.",
                    )
                    views.setOnClickPendingIntent(R.id.widget_art, openReady(context, ready.runId))
                } else {
                    views.setImageViewBitmap(
                        R.id.widget_art,
                        WidgetArt.draw(context, look, width, height, density),
                    )
                    views.setContentDescription(
                        R.id.widget_art,
                        "Ankr: ${look.big.replace('\n', ' ')}, ${look.sub}. Tap to log.",
                    )
                    views.setOnClickPendingIntent(R.id.widget_art, logFood(context))
                }
                manager.updateAppWidget(id, views)
            }
        }

        private fun logFood(context: Context): PendingIntent = PendingIntent.getActivity(
            context,
            0,
            Intent(context, ShortcutActivity::class.java)
                .setAction(ShortcutActivity.ACTION_LOG_FOOD)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )

        /** The checklist in the app (ankr://app/ready?run=…). */
        private fun openReady(context: Context, runId: String): PendingIntent =
            PendingIntent.getActivity(
                context,
                1,
                AppLinks.open(context, AppLinks.page(context, "/ready", "run", runId)),
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
            )

        private fun tickIntent(context: Context): PendingIntent = PendingIntent.getBroadcast(
            context,
            0,
            Intent(context, AnkrWidget::class.java).setAction(ACTION_TICK),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )

        /** The next redraw: in 5 minutes, or just after the next phase starts if sooner. */
        private fun scheduleTick(context: Context) {
            val now = System.currentTimeMillis()
            val toPhase = plan(context).nextPhaseAfter(now)?.let { it - now + 1_000 }
            val every = if (ReadyLook.at(context, now) != null) READY_TICK_MS else TICK_MS
            val wait = minOf(every, toPhase ?: every).coerceAtLeast(MIN_WAIT_MS)
            val alarms = context.getSystemService(AlarmManager::class.java) ?: return
            alarms.setWindow(
                AlarmManager.ELAPSED_REALTIME,
                SystemClock.elapsedRealtime() + wait,
                60_000L,
                tickIntent(context),
            )
        }

        private fun cancelTick(context: Context) {
            context.getSystemService(AlarmManager::class.java)?.cancel(tickIntent(context))
        }
    }
}
