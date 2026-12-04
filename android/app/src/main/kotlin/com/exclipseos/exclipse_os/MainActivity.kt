package com.exclipseos.exclipse_os

import android.content.Intent
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel

/**
 * Hosts the Flutter launcher and wires every native channel the Dart side uses:
 *  - exclipseos/system        (default-home, panels, torch, volume, brightness, wallpaper...)
 *  - exclipseos/apps          (+ exclipseos/packages events)
 *  - exclipseos/media         (+ /events)
 *  - exclipseos/notifications (+ /events)
 *  - exclipseos/widgets       (+ platform view exclipseos/appwidget)
 *  - exclipseos/lifecycle     (paused / resumed / home)
 *  - exclipseos/battery
 */
class MainActivity : FlutterActivity() {
    private var lifecycleSink: EventChannel.EventSink? = null
    private var system: SystemBridge? = null
    private var widgets: WidgetBridge? = null
    private var apps: AppsBridge? = null
    private var battery: BatteryBridge? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger

        system = SystemBridge(this, messenger)
        apps = AppsBridge(this, messenger)
        battery = BatteryBridge(this, messenger)
        MediaBridge(this, messenger)
        NotificationBridge(this, messenger)

        val w = WidgetBridge(this, messenger)
        widgets = w
        flutterEngine.platformViewsController.registry
            .registerViewFactory("exclipseos/appwidget", w.factory)

        EventChannel(messenger, "exclipseos/lifecycle").setStreamHandler(
            object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    lifecycleSink = events
                }

                override fun onCancel(arguments: Any?) {
                    lifecycleSink = null
                }
            }
        )
    }

    private val screenOffReceiver = object : android.content.BroadcastReceiver() {
        override fun onReceive(context: android.content.Context?, intent: Intent?) {
            if (intent?.action == Intent.ACTION_SCREEN_OFF) lifecycleSink?.success("screenOff")
        }
    }

    private val ringerReceiver = object : android.content.BroadcastReceiver() {
        override fun onReceive(context: android.content.Context?, intent: Intent?) {
            if (intent?.action == android.media.AudioManager.RINGER_MODE_CHANGED_ACTION) {
                lifecycleSink?.success("ringer:" + intent.getIntExtra(android.media.AudioManager.EXTRA_RINGER_MODE, 2))
            }
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        try {
            registerReceiver(screenOffReceiver, android.content.IntentFilter(Intent.ACTION_SCREEN_OFF))
        } catch (_: Exception) {
        }
        try {
            registerReceiver(ringerReceiver, android.content.IntentFilter(android.media.AudioManager.RINGER_MODE_CHANGED_ACTION))
        } catch (_: Exception) {
        }
    }

    override fun onStart() {
        super.onStart()
        widgets?.startListening()
    }

        try {
            unregisterReceiver(ringerReceiver)
        } catch (_: Exception) {
        }
    override fun onStop() {
        widgets?.stopListening()
        super.onStop()
    }

    override fun onPause() {
        lifecycleSink?.success("paused")
        super.onPause()
    }

    override fun onResume() {
        super.onResume()
        lifecycleSink?.success("resumed")
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        // Pressing Home while the launcher is already on top lands here.
        if (intent.hasCategory(Intent.CATEGORY_HOME)) {
            lifecycleSink?.success("home")
        }
    }

    @Suppress("DEPRECATION")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (widgets?.handleResult(requestCode, resultCode, data) == true) return
        system?.handleResult(requestCode, resultCode, data)
    }

    override fun onDestroy() {
        try {
            unregisterReceiver(screenOffReceiver)
        } catch (_: Exception) {
        }
        apps?.dispose()
        battery?.dispose()
        super.onDestroy()
    }
}
