package com.buno.buno

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.net.Uri
import android.os.SystemClock
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetProvider

/**
 * Buno home-screen widgets (N3_Home_Widgets). The text comes ready to show
 * from lib/data/widget_bridge.dart (home_widget); without it the N3
 * reference values show.
 */
internal class BunoWidgetData(prefs: SharedPreferences) {
  private val p = prefs
  private fun s(key: String, fallback: String) = p.getString(key, null) ?: fallback

  val rtl = p.getBoolean("rtl", true)
  val battery: Int? = s("battery", "55").toIntOrNull()
  val batteryLabel = s("batteryLabel", "موبايلك")
  val nearestLabel = s("nearestLabel", "أقرب محطة")
  val nearestName = s("nearestName", "التحرير")
  val nearestFull = s("nearestFull", "محطة التحرير")
  val nearestWalk = s("nearestWalk", "3 د")
  val nearestWalkLine = s("nearestWalkLine", "3 د مشي")
  val nearestReady = s("nearestReady", "4 جاهزين")
  val returnName = s("returnName", "التحرير")
  val returnFreeShort = s("returnFreeShort", "3 فاضيين")
  val renting = p.getBoolean("renting", false)
  val rentalStart: Long? = s("rentalStart", "").toLongOrNull()
  val rentalTitle = s("rentalTitle", "معاك بونو")
  val returnIn = s("returnIn", "رجّعه في")
  val scanLabel = s("scanLabel", "امسح وخد بونو")
}

internal object BunoWidgetUi {
  const val GREEN = 0xFF39FF88.toInt()
  const val BLUE = 0xFF7FB9FF.toInt()
  const val MUTED = 0xFF8B918C.toInt()

  fun link(context: Context, uri: String): PendingIntent =
    HomeWidgetLaunchIntent.getActivity(context, MainActivity::class.java, Uri.parse(uri))

  fun direction(views: RemoteViews, root: Int, d: BunoWidgetData) {
    views.setInt(root, "setLayoutDirection", if (d.rtl) View.LAYOUT_DIRECTION_RTL else View.LAYOUT_DIRECTION_LTR)
  }

  /** Battery ring: one of three tinted rings (green ≥50, amber ≥20, red). */
  fun ring(views: RemoteViews, d: BunoWidgetData, green: Int, amber: Int, red: Int, label: Int) {
    val p = d.battery
    val shown = when {
      p == null -> green
      p >= 50 -> green
      p >= 20 -> amber
      else -> red
    }
    for (id in intArrayOf(green, amber, red)) {
      views.setViewVisibility(id, if (id == shown) View.VISIBLE else View.GONE)
      views.setProgressBar(id, 100, p ?: 0, false)
    }
    views.setTextViewText(label, if (p == null) "--%" else "$p%")
  }
}

/** Small: battery ring + nearest station · walk. */
class BatteryWidgetProvider : HomeWidgetProvider() {
  override fun onUpdate(context: Context, appWidgetManager: AppWidgetManager, appWidgetIds: IntArray, widgetData: SharedPreferences) {
    val d = BunoWidgetData(widgetData)
    for (id in appWidgetIds) {
      val v = RemoteViews(context.packageName, R.layout.widget_battery)
      BunoWidgetUi.direction(v, R.id.widget_root, d)
      v.setTextViewText(R.id.title, d.batteryLabel)
      BunoWidgetUi.ring(v, d, R.id.ring_green, R.id.ring_amber, R.id.ring_red, R.id.ring_label)
      v.setTextViewText(R.id.footer, "${d.nearestName} · ${d.nearestWalk}")
      v.setOnClickPendingIntent(R.id.widget_root, BunoWidgetUi.link(context, "buno://home"))
      appWidgetManager.updateAppWidget(id, v)
    }
  }
}

/** Small: the rental with a live chronometer, else the nearest station. */
class RentalWidgetProvider : HomeWidgetProvider() {
  override fun onUpdate(context: Context, appWidgetManager: AppWidgetManager, appWidgetIds: IntArray, widgetData: SharedPreferences) {
    val d = BunoWidgetData(widgetData)
    val start = d.rentalStart
    val renting = d.renting && start != null
    for (id in appWidgetIds) {
      val v = RemoteViews(context.packageName, R.layout.widget_rental)
      BunoWidgetUi.direction(v, R.id.widget_root, d)
      v.setViewVisibility(R.id.renting_group, if (renting) View.VISIBLE else View.GONE)
      v.setViewVisibility(R.id.idle_group, if (renting) View.GONE else View.VISIBLE)
      if (renting) {
        v.setTextViewText(R.id.title, d.rentalTitle)
        v.setTextColor(R.id.title, BunoWidgetUi.BLUE)
        // Chronometer counts on elapsedRealtime; shift the wall-clock start.
        val base = SystemClock.elapsedRealtime() - (System.currentTimeMillis() - start!!)
        v.setChronometer(R.id.timer, base, null, true)
        v.setTextViewText(R.id.return_in, d.returnIn)
        v.setTextViewText(R.id.return_place, "${d.returnName} · ${d.returnFreeShort}")
      } else {
        v.setTextViewText(R.id.title, d.nearestLabel)
        v.setTextColor(R.id.title, BunoWidgetUi.MUTED)
        v.setChronometer(R.id.timer, SystemClock.elapsedRealtime(), null, false)
        v.setTextViewText(R.id.station, d.nearestName)
        v.setTextViewText(R.id.ready, d.nearestReady)
        v.setTextViewText(R.id.walk, d.nearestWalkLine)
      }
      v.setOnClickPendingIntent(R.id.widget_root, BunoWidgetUi.link(context, "buno://home"))
      appWidgetManager.updateAppWidget(id, v)
    }
  }
}

/** Medium: nearest station, walk · ready, battery ring, scan button. */
class NearestWidgetProvider : HomeWidgetProvider() {
  override fun onUpdate(context: Context, appWidgetManager: AppWidgetManager, appWidgetIds: IntArray, widgetData: SharedPreferences) {
    val d = BunoWidgetData(widgetData)
    for (id in appWidgetIds) {
      val v = RemoteViews(context.packageName, R.layout.widget_nearest)
      BunoWidgetUi.direction(v, R.id.widget_root, d)
      v.setTextViewText(R.id.label, d.nearestLabel)
      v.setTextViewText(R.id.station, d.nearestFull)
      v.setTextViewText(R.id.walk, "${d.nearestWalkLine} · ")
      v.setTextViewText(R.id.ready, d.nearestReady)
      BunoWidgetUi.ring(v, d, R.id.ring_green, R.id.ring_amber, R.id.ring_red, R.id.ring_label)
      v.setTextViewText(R.id.scan, d.scanLabel)
      v.setOnClickPendingIntent(R.id.widget_root, BunoWidgetUi.link(context, "buno://home"))
      v.setOnClickPendingIntent(R.id.scan, BunoWidgetUi.link(context, "buno://scan"))
      appWidgetManager.updateAppWidget(id, v)
    }
  }
}
