package com.exclipseos.exclipse_os

import android.app.Activity
import android.app.ActivityOptions
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.drawable.Drawable
import android.net.Uri
import android.os.Build
import android.provider.Settings
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream

/** Installed launchable apps, launching (with optional system animation), app info / uninstall. */
class AppsBridge(private val activity: Activity, messenger: BinaryMessenger) {
    private val channel = MethodChannel(messenger, "exclipseos/apps")
    private var sink: EventChannel.EventSink? = null
    private var receiver: BroadcastReceiver? = null

    init {
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "list" -> {
                    val iconSize = (call.argument<Int>("iconSize") ?: 160)
                    Thread {
                        try {
                            val list = loadApps(iconSize)
                            activity.runOnUiThread { result.success(list) }
                        } catch (e: Exception) {
                            activity.runOnUiThread { result.error("apps", e.message, null) }
                        }
                    }.start()
                }
                "launch" -> {
                    val pkg = call.argument<String>("package")
                    if (pkg == null) {
                        result.success(false)
                    } else {
                        result.success(
                            launch(
                                pkg,
                                call.argument<String>("anim") ?: "none",
                                call.argument<Int>("left") ?: 0,
                                call.argument<Int>("top") ?: 0,
                                call.argument<Int>("width") ?: 0,
                                call.argument<Int>("height") ?: 0
                            )
                        )
                    }
                }
                "appInfo" -> {
                    val pkg = call.argument<String>("package")
                    if (pkg != null) {
                        val i = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS)
                        i.data = Uri.parse("package:$pkg")
                        i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        activity.startActivity(i)
                    }
                    result.success(null)
                }
                "uninstall" -> {
                    val pkg = call.argument<String>("package")
                    if (pkg != null) {
                        val i = Intent(Intent.ACTION_DELETE)
                        i.data = Uri.parse("package:$pkg")
                        i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        activity.startActivity(i)
                    }
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }

        EventChannel(messenger, "exclipseos/packages").setStreamHandler(
            object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    sink = events
                    registerReceiver()
                }

                override fun onCancel(arguments: Any?) {
                    unregisterReceiver()
                    sink = null
                }
            }
        )
    }

    private fun registerReceiver() {
        if (receiver != null) return
        val r = object : BroadcastReceiver() {
            override fun onReceive(context: Context?, intent: Intent?) {
                sink?.success(intent?.dataString ?: "changed")
            }
        }
        val filter = IntentFilter()
        filter.addAction(Intent.ACTION_PACKAGE_ADDED)
        filter.addAction(Intent.ACTION_PACKAGE_REMOVED)
        filter.addAction(Intent.ACTION_PACKAGE_CHANGED)
        filter.addAction(Intent.ACTION_PACKAGE_REPLACED)
        filter.addDataScheme("package")
        activity.registerReceiver(r, filter)
        receiver = r
    }

    private fun unregisterReceiver() {
        receiver?.let {
            try {
                activity.unregisterReceiver(it)
            } catch (_: Exception) {
            }
        }
        receiver = null
    }

    fun dispose() = unregisterReceiver()

    private fun loadApps(iconSize: Int): List<Map<String, Any?>> {
        val pm = activity.packageManager
        val main = Intent(Intent.ACTION_MAIN, null)
        main.addCategory(Intent.CATEGORY_LAUNCHER)
        val infos = pm.queryIntentActivities(main, 0)
        val seen = HashSet<String>()
        val out = ArrayList<Map<String, Any?>>()
        for (info in infos) {
            val pkg = info.activityInfo.packageName
            if (pkg == activity.packageName) continue
            if (!seen.add(pkg)) continue
            val label = info.loadLabel(pm).toString()
            var icon: ByteArray? = null
            try {
                icon = drawableToPng(info.loadIcon(pm), iconSize)
            } catch (_: Throwable) {
            }
            out.add(mapOf("package" to pkg, "name" to label, "icon" to icon))
        }
        return out
    }

    private fun drawableToPng(d: Drawable, size: Int): ByteArray {
        var bmp: Bitmap
        if (Build.VERSION.SDK_INT >= 26 && d is android.graphics.drawable.AdaptiveIconDrawable) {
            // draw both layers un-masked so Flutter can apply the user's icon shape
            val full = (size * 108f / 72f).toInt()
            val big = Bitmap.createBitmap(full, full, Bitmap.Config.ARGB_8888)
            val c = Canvas(big)
            d.background?.let {
                it.setBounds(0, 0, full, full)
                it.draw(c)
            }
            d.foreground?.let {
                it.setBounds(0, 0, full, full)
                it.draw(c)
            }
            val inset = (full - size) / 2
            bmp = Bitmap.createBitmap(big, inset, inset, size, size)
            big.recycle()
        } else {
            bmp = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
            val canvas = Canvas(bmp)
            d.setBounds(0, 0, size, size)
            d.draw(canvas)
        }
        val bos = ByteArrayOutputStream()
        bmp.compress(Bitmap.CompressFormat.PNG, 100, bos)
        bmp.recycle()
        return bos.toByteArray()
    }

    private fun launch(pkg: String, anim: String, l: Int, t: Int, w: Int, h: Int): Boolean {
        val intent = activity.packageManager.getLaunchIntentForPackage(pkg) ?: return false
        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_RESET_TASK_IF_NEEDED)
        return try {
            val view = activity.window.decorView
            val options: ActivityOptions? = when (anim) {
                "scale" -> ActivityOptions.makeScaleUpAnimation(view, l, t, w, h)
                "reveal" ->
                    if (Build.VERSION.SDK_INT >= 23)
                        ActivityOptions.makeClipRevealAnimation(view, l, t, w, h)
                    else null
                "none" -> ActivityOptions.makeCustomAnimation(activity, 0, 0)
                else -> null
            }
            if (options != null) activity.startActivity(intent, options.toBundle())
            else activity.startActivity(intent)
            true
        } catch (e: Exception) {
            false
        }
    }
}
