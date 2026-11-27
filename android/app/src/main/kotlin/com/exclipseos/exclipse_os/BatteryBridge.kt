package com.exclipseos.exclipse_os

import android.app.Activity
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.os.BatteryManager
import android.os.Build
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

/** Battery level / charging state (snapshot + live events). */
class BatteryBridge(private val activity: Activity, messenger: BinaryMessenger) {
    private var sink: EventChannel.EventSink? = null
    private var receiver: BroadcastReceiver? = null

    init {
        MethodChannel(messenger, "exclipseos/battery/query").setMethodCallHandler { call, result ->
            if (call.method == "get") {
                val i = activity.registerReceiver(null, IntentFilter(Intent.ACTION_BATTERY_CHANGED))
                result.success(i?.let { toMap(it) })
            } else result.notImplemented()
        }
        EventChannel(messenger, "exclipseos/battery").setStreamHandler(
            object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    sink = events
                    val r = object : BroadcastReceiver() {
                        override fun onReceive(context: Context?, intent: Intent?) {
                            if (intent != null) sink?.success(toMap(intent))
                        }
                    }
                    val filter = IntentFilter(Intent.ACTION_BATTERY_CHANGED)
                    if (Build.VERSION.SDK_INT >= 33) {
                        activity.registerReceiver(r, filter, Context.RECEIVER_NOT_EXPORTED)
                    } else {
                        activity.registerReceiver(r, filter)
                    }
                    receiver = r
                }

                override fun onCancel(arguments: Any?) {
                    dispose()
                    sink = null
                }
            }
        )
    }

    fun dispose() {
        receiver?.let {
            try {
                activity.unregisterReceiver(it)
            } catch (_: Exception) {
            }
        }
        receiver = null
    }

    private fun toMap(i: Intent): Map<String, Any> {
        val level = i.getIntExtra(BatteryManager.EXTRA_LEVEL, -1)
        val scale = i.getIntExtra(BatteryManager.EXTRA_SCALE, 100)
        val status = i.getIntExtra(BatteryManager.EXTRA_STATUS, -1)
        val plugged = i.getIntExtra(BatteryManager.EXTRA_PLUGGED, 0)
        val charging = status == BatteryManager.BATTERY_STATUS_CHARGING ||
            status == BatteryManager.BATTERY_STATUS_FULL
        return mapOf(
            "level" to (if (scale > 0) level * 100 / scale else level),
            "charging" to charging,
            "plugged" to (plugged != 0)
        )
    }
}
