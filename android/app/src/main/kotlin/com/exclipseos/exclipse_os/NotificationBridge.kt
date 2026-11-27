package com.exclipseos.exclipse_os

import android.app.Activity
import android.app.Notification
import android.os.Handler
import android.os.Looper
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

/** Listener service: streams real notifications to Flutter. Needs Notification Access. */
class ExclipseNotificationService : NotificationListenerService() {
    companion object {
        var instance: ExclipseNotificationService? = null
        var sink: EventChannel.EventSink? = null
        private val handler = Handler(Looper.getMainLooper())

        fun emit(map: Map<String, Any?>) {
            handler.post { sink?.success(map) }
        }

        fun toMap(type: String, sbn: StatusBarNotification, appName: String): Map<String, Any?>? {
            val n = sbn.notification ?: return null
            if ((n.flags and Notification.FLAG_GROUP_SUMMARY) != 0) return null
            val extras = n.extras
            val title = extras?.getCharSequence(Notification.EXTRA_TITLE)?.toString() ?: ""
            val text = (extras?.getCharSequence(Notification.EXTRA_BIG_TEXT)
                ?: extras?.getCharSequence(Notification.EXTRA_TEXT))?.toString() ?: ""
            val max = extras?.getInt(Notification.EXTRA_PROGRESS_MAX, 0) ?: 0
            val prog = extras?.getInt(Notification.EXTRA_PROGRESS, 0) ?: 0
            val indeterminate = extras?.getBoolean(Notification.EXTRA_PROGRESS_INDETERMINATE, false) ?: false
            return mapOf(
                "type" to type,
                "key" to sbn.key,
                "packageName" to sbn.packageName,
                "appName" to appName,
                "title" to title,
                "text" to text,
                "when" to sbn.postTime,
                "ongoing" to ((n.flags and Notification.FLAG_ONGOING_EVENT) != 0),
                "category" to (n.category ?: ""),
                "progress" to (if (max > 0 && !indeterminate) prog.toDouble() / max else -1.0),
                "indeterminate" to indeterminate
            )
        }
    }

    private fun label(pkg: String): String {
        return try {
            val pm = packageManager
            pm.getApplicationLabel(pm.getApplicationInfo(pkg, 0)).toString()
        } catch (e: Exception) {
            pkg
        }
    }

    private fun interesting(sbn: StatusBarNotification): Boolean {
        if (sbn.packageName == packageName) return false
        val cat = sbn.notification?.category
        if (cat == Notification.CATEGORY_TRANSPORT) return false // media handled separately
        return true
    }

    override fun onListenerConnected() {
        instance = this
        super.onListenerConnected()
    }

    override fun onListenerDisconnected() {
        instance = null
        super.onListenerDisconnected()
    }

    override fun onNotificationPosted(sbn: StatusBarNotification) {
        if (!interesting(sbn)) return
        toMap("posted", sbn, label(sbn.packageName))?.let { emit(it) }
    }

    override fun onNotificationRemoved(sbn: StatusBarNotification) {
        emit(mapOf("type" to "removed", "key" to sbn.key, "packageName" to sbn.packageName))
    }

    fun snapshot(): List<Map<String, Any?>> {
        val out = ArrayList<Map<String, Any?>>()
        try {
            for (sbn in activeNotifications) {
                if (!interesting(sbn)) continue
                toMap("posted", sbn, label(sbn.packageName))?.let { out.add(it) }
            }
        } catch (_: Exception) {
        }
        return out
    }
}

class NotificationBridge(private val activity: Activity, messenger: BinaryMessenger) {
    init {
        MethodChannel(messenger, "exclipseos/notifications").setMethodCallHandler { call, result ->
            val svc = ExclipseNotificationService.instance
            when (call.method) {
                "active" -> result.success(svc?.snapshot() ?: emptyList<Map<String, Any?>>())
                "dismiss" -> {
                    val key = call.argument<String>("key")
                    if (key != null) svc?.cancelNotification(key)
                    result.success(svc != null)
                }
                "dismissAll" -> {
                    svc?.cancelAllNotifications()
                    result.success(svc != null)
                }
                "open" -> {
                    val key = call.argument<String>("key")
                    var ok = false
                    try {
                        val sbn = svc?.activeNotifications?.firstOrNull { it.key == key }
                        sbn?.notification?.contentIntent?.send()
                        ok = sbn?.notification?.contentIntent != null
                    } catch (_: Exception) {
                    }
                    result.success(ok)
                }
                else -> result.notImplemented()
            }
        }
        EventChannel(messenger, "exclipseos/notifications/events").setStreamHandler(
            object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    ExclipseNotificationService.sink = events
                }

                override fun onCancel(arguments: Any?) {
                    ExclipseNotificationService.sink = null
                }
            }
        )
    }
}
