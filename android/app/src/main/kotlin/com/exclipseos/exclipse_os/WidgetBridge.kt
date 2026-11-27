package com.exclipseos.exclipse_os

import android.app.Activity
import android.appwidget.AppWidgetHost
import android.appwidget.AppWidgetHostView
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProviderInfo
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.Canvas
import android.util.Base64
import android.view.View
import android.widget.FrameLayout
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMessageCodec
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory
import java.io.ByteArrayOutputStream

/** Real Android AppWidgetHost: lists providers, binds, configures, renders as a platform view. */
class WidgetBridge(private val activity: Activity, messenger: BinaryMessenger) {
    private val hostId = 1024
    private val reqBind = 7101
    private val reqConfigure = 7102
    private val manager = AppWidgetManager.getInstance(activity)
    private val host = AppWidgetHost(activity, hostId)
    private val channel = MethodChannel(messenger, "exclipseos/widgets")
    private var pendingId = -1
    private var listening = false

    val factory = object : PlatformViewFactory(StandardMessageCodec.INSTANCE) {
        override fun create(context: Context?, viewId: Int, args: Any?): PlatformView {
            val map = args as? Map<*, *>
            val id = (map?.get("widgetId") as? Number)?.toInt() ?: -1
            return HostedWidget(activity, id)
        }
    }

    init {
        channel.setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "listWidgets" -> result.success(listProviders())
                    "pickWidget" -> {
                        val provider = call.argument<String>("provider")
                        if (provider == null) result.success(null) else {
                            startPick(provider)
                            result.success(null)
                        }
                    }
                    "configureWidget" -> {
                        val id = call.argument<Int>("widgetId") ?: -1
                        val info = manager.getAppWidgetInfo(id)
                        if (info?.configure != null) {
                            host.startAppWidgetConfigureActivityForResult(activity, id, 0, reqConfigure, null)
                            result.success(null)
                        } else result.error("noconfig", "No configuration screen", null)
                    }
                    "deleteWidget" -> {
                        host.deleteAppWidgetId(call.argument<Int>("widgetId") ?: -1)
                        result.success(null)
                    }
                    "updateWidgetSize" -> result.success(null) // size is derived from the hosting view
                    else -> result.notImplemented()
                }
            } catch (e: Exception) {
                result.error("widgets", e.message, null)
            }
        }
    }

    fun startListening() {
        if (listening) return
        try {
            host.startListening()
            listening = true
        } catch (_: Exception) {
        }
    }

    fun stopListening() {
        if (!listening) return
        try {
            host.stopListening()
        } catch (_: Exception) {
        }
        listening = false
    }

    private fun startPick(provider: String) {
        val cn = ComponentName.unflattenFromString(provider) ?: return notifyPicked(-1)
        val id = host.allocateAppWidgetId()
        pendingId = id
        if (manager.bindAppWidgetIdIfAllowed(id, cn)) {
            afterBind(id)
        } else {
            val i = Intent(AppWidgetManager.ACTION_APPWIDGET_BIND)
            i.putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, id)
            i.putExtra(AppWidgetManager.EXTRA_APPWIDGET_PROVIDER, cn)
            @Suppress("DEPRECATION")
            activity.startActivityForResult(i, reqBind)
        }
    }

    private fun afterBind(id: Int) {
        val info = manager.getAppWidgetInfo(id)
        if (info?.configure != null) {
            host.startAppWidgetConfigureActivityForResult(activity, id, 0, reqConfigure, null)
        } else notifyPicked(id)
    }

    private fun notifyPicked(id: Int) {
        channel.invokeMethod("widgetPicked", mapOf("widgetId" to id))
    }

    /** Returns true when the request code belonged to the widget flow. */
    fun handleResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode != reqBind && requestCode != reqConfigure) return false
        val id = pendingId
        if (resultCode == Activity.RESULT_OK && id >= 0) {
            if (requestCode == reqBind) afterBind(id) else notifyPicked(id)
        } else {
            if (id >= 0) host.deleteAppWidgetId(id)
            pendingId = -1
            notifyPicked(-1)
        }
        if (requestCode == reqConfigure) pendingId = -1
        return true
    }

    private fun listProviders(): List<Map<String, Any?>> {
        val pm = activity.packageManager
        val out = ArrayList<Map<String, Any?>>()
        for (p in manager.installedProviders) {
            var preview: String? = null
            try {
                val d = p.loadPreviewImage(activity, 0) ?: p.loadIcon(activity, 0)
                if (d != null) {
                    val w = 320
                    val ratio = if (d.intrinsicWidth > 0) d.intrinsicHeight.toFloat() / d.intrinsicWidth else 0.6f
                    val h = (w * ratio).toInt().coerceIn(80, 520)
                    val bmp = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
                    d.setBounds(0, 0, w, h)
                    d.draw(Canvas(bmp))
                    val bos = ByteArrayOutputStream()
                    bmp.compress(Bitmap.CompressFormat.PNG, 90, bos)
                    preview = Base64.encodeToString(bos.toByteArray(), Base64.NO_WRAP)
                }
            } catch (_: Throwable) {
            }
            val appLabel = try {
                pm.getApplicationLabel(pm.getApplicationInfo(p.provider.packageName, 0)).toString()
            } catch (e: Exception) {
                p.provider.packageName
            }
            val density = activity.resources.displayMetrics.density
            out.add(
                mapOf(
                    "id" to p.provider.flattenToString(),
                    "label" to p.loadLabel(pm),
                    "appName" to appLabel,
                    "packageName" to p.provider.packageName,
                    "provider" to p.provider.flattenToString(),
                    "minWidth" to Math.round(p.minWidth / density),
                    "minHeight" to Math.round(p.minHeight / density),
                    "resizeMode" to p.resizeMode,
                    "previewBase64" to preview,
                    "configureComponent" to p.configure?.flattenToString()
                )
            )
        }
        return out
    }

    private inner class HostedWidget(private val ctx: Activity, private val id: Int) : PlatformView {
        private val container = object : FrameLayout(ctx) {
            override fun onSizeChanged(w: Int, h: Int, oldw: Int, oldh: Int) {
                super.onSizeChanged(w, h, oldw, oldh)
                val d = ctx.resources.displayMetrics.density
                val wd = (w / d).toInt()
                val hd = (h / d).toInt()
                for (i in 0 until childCount) {
                    val c = getChildAt(i)
                    if (c is AppWidgetHostView) c.updateAppWidgetSize(null, wd, hd, wd, hd)
                }
            }
        }

        init {
            val info = manager.getAppWidgetInfo(id)
            if (info != null) {
                try {
                    val view = host.createView(ctx, id, info)
                    view.setAppWidget(id, info)
                    container.addView(
                        view,
                        FrameLayout.LayoutParams(
                            FrameLayout.LayoutParams.MATCH_PARENT,
                            FrameLayout.LayoutParams.MATCH_PARENT
                        )
                    )
                } catch (_: Throwable) {
                }
            }
        }

        override fun getView(): View = container
        override fun dispose() {
            container.removeAllViews()
        }
    }
}
