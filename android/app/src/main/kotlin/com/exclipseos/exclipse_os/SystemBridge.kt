package com.exclipseos.exclipse_os

import android.app.Activity
import android.app.WallpaperManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.hardware.camera2.CameraManager
import android.media.AudioManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.FileOutputStream

/** System-level helpers: default home, settings panels, torch, volume, brightness, wallpaper. */
class SystemBridge(private val activity: Activity, messenger: BinaryMessenger) {
    private val channel = MethodChannel(messenger, "exclipseos/system")
    private var pendingPick: MethodChannel.Result? = null
    private var pickKind: String = "wallpaper"
    private val reqPick = 7301
    private var torchOn = false
    private var recorder: android.media.MediaRecorder? = null
    private var recFile: File? = null

    init {
        channel.setMethodCallHandler { call, result ->
            try {
                handle(call.method, call, result)
            } catch (e: Exception) {
                result.error("system", e.message, null)
            }
        }
    }

    private fun handle(
        method: String,
        call: io.flutter.plugin.common.MethodCall,
        result: MethodChannel.Result
    ) {
        when (method) {
            "isDefaultHome" -> {
                val i = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_HOME)
                val ri = activity.packageManager.resolveActivity(i, 0)
                result.success(ri?.activityInfo?.packageName == activity.packageName)
            }
            "openHomeSettings" -> {
                val i = Intent(Settings.ACTION_HOME_SETTINGS)
                try {
                    activity.startActivity(i)
                } catch (e: Exception) {
                    activity.startActivity(Intent(Settings.ACTION_SETTINGS))
                }
                result.success(null)
            }
            "notificationAccess" -> {
                val flat = Settings.Secure.getString(
                    activity.contentResolver, "enabled_notification_listeners"
                )
                result.success(flat?.contains(activity.packageName) == true)
            }
            "openNotificationAccess" -> {
                activity.startActivity(Intent("android.settings.ACTION_NOTIFICATION_LISTENER_SETTINGS"))
                result.success(null)
            }
            "openPanel" -> {
                openPanel(call.argument<String>("name") ?: "settings")
                result.success(null)
            }
            "openUrl" -> {
                val url = call.argument<String>("url")
                if (url != null) {
                    val i = Intent(Intent.ACTION_VIEW, Uri.parse(url))
                    i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    activity.startActivity(i)
                }
                result.success(null)
            }
            "setTorch" -> {
                val on = call.argument<Boolean>("on") ?: false
                val level = call.argument<Int>("level") ?: 0
                val cm = activity.getSystemService(Context.CAMERA_SERVICE) as CameraManager
                var ok = false
                for (id in cm.cameraIdList) {
                    val has = cm.getCameraCharacteristics(id)
                        .get(android.hardware.camera2.CameraCharacteristics.FLASH_INFO_AVAILABLE)
                    if (has == true) {
                        if (on && level > 0 && Build.VERSION.SDK_INT >= 33) {
                            val max = cm.getCameraCharacteristics(id)
                                .get(android.hardware.camera2.CameraCharacteristics.FLASH_INFO_STRENGTH_MAXIMUM_LEVEL) ?: 1
                            if (max > 1) {
                                cm.turnOnTorchWithStrengthLevel(id, level.coerceIn(1, max))
                            } else {
                                cm.setTorchMode(id, true)
                            }
                        } else {
                            cm.setTorchMode(id, on)
                        }
                        torchOn = on
                        ok = true
                        break
                    }
                }
                result.success(ok)
            }
            "torchMax" -> {
                var max = 1
                if (Build.VERSION.SDK_INT >= 33) {
                    val cm = activity.getSystemService(Context.CAMERA_SERVICE) as CameraManager
                    for (id in cm.cameraIdList) {
                        val ch = cm.getCameraCharacteristics(id)
                        if (ch.get(android.hardware.camera2.CameraCharacteristics.FLASH_INFO_AVAILABLE) == true) {
                            max = ch.get(android.hardware.camera2.CameraCharacteristics.FLASH_INFO_STRENGTH_MAXIMUM_LEVEL) ?: 1
                            break
                        }
                    }
                }
                result.success(max)
            }
            "recStart" -> {
                if (activity.checkSelfPermission(android.Manifest.permission.RECORD_AUDIO) != android.content.pm.PackageManager.PERMISSION_GRANTED) {
                    activity.requestPermissions(arrayOf(android.Manifest.permission.RECORD_AUDIO), 7302)
                    result.success("permission")
                } else {
                    try {
                        val dir = activity.getExternalFilesDir(android.os.Environment.DIRECTORY_MUSIC) ?: activity.filesDir
                        val f = File(dir, "recording_" + System.currentTimeMillis() + ".m4a")
                        @Suppress("DEPRECATION")
                        val r = if (Build.VERSION.SDK_INT >= 31) android.media.MediaRecorder(activity) else android.media.MediaRecorder()
                        r.setAudioSource(android.media.MediaRecorder.AudioSource.MIC)
                        r.setOutputFormat(android.media.MediaRecorder.OutputFormat.MPEG_4)
                        r.setAudioEncoder(android.media.MediaRecorder.AudioEncoder.AAC)
                        r.setAudioEncodingBitRate(128000)
                        r.setAudioSamplingRate(44100)
                        r.setOutputFile(f.absolutePath)
                        r.prepare()
                        r.start()
                        recorder = r
                        recFile = f
                        result.success("ok")
                    } catch (e: Exception) {
                        recorder = null
                        result.success("error")
                    }
                }
            }
            "recStop" -> {
                val r = recorder
                val f = recFile
                recorder = null
                var path: String? = null
                if (r != null) {
                    try {
                        r.stop()
                        path = f?.absolutePath
                    } catch (_: Exception) {
                    }
                    try {
                        r.release()
                    } catch (_: Exception) {
                    }
                }
                result.success(path)
            }
            "getTorch" -> result.success(torchOn)
            "getVolume" -> {
                val am = activity.getSystemService(Context.AUDIO_SERVICE) as AudioManager
                val max = am.getStreamMaxVolume(AudioManager.STREAM_MUSIC).coerceAtLeast(1)
                result.success(am.getStreamVolume(AudioManager.STREAM_MUSIC).toDouble() / max)
            }
            "setVolume" -> {
                val v = call.argument<Double>("value") ?: 0.0
                val am = activity.getSystemService(Context.AUDIO_SERVICE) as AudioManager
                val max = am.getStreamMaxVolume(AudioManager.STREAM_MUSIC)
                am.setStreamVolume(AudioManager.STREAM_MUSIC, Math.round(v * max).toInt(), 0)
                result.success(null)
            }
            "getBrightness" -> {
                val cur = activity.window.attributes.screenBrightness
                if (cur >= 0f) {
                    result.success(cur.toDouble())
                } else {
                    val sys = try {
                        Settings.System.getInt(activity.contentResolver, Settings.System.SCREEN_BRIGHTNESS)
                    } catch (e: Exception) {
                        128
                    }
                    result.success(sys / 255.0)
                }
            }
            "setBrightness" -> {
                val v = (call.argument<Double>("value") ?: 0.5).toFloat()
                val lp = activity.window.attributes
                lp.screenBrightness = v.coerceIn(0.01f, 1f)
                activity.window.attributes = lp
                result.success(null)
            }
            "systemWallpaper" -> {
                Thread {
                    var bytes: ByteArray? = null
                    try {
                        val wm = WallpaperManager.getInstance(activity)
                        val d = wm.drawable
                        if (d != null) {
                            val w = 1080
                            val ratio = if (d.intrinsicWidth > 0) d.intrinsicHeight.toFloat() / d.intrinsicWidth else 2f
                            val h = (w * ratio).toInt().coerceIn(600, 3000)
                            val bmp = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
                            val c = Canvas(bmp)
                            d.setBounds(0, 0, w, h)
                            d.draw(c)
                            val bos = ByteArrayOutputStream()
                            bmp.compress(Bitmap.CompressFormat.JPEG, 90, bos)
                            bytes = bos.toByteArray()
                        }
                    } catch (_: Throwable) {
                    }
                    activity.runOnUiThread { result.success(bytes) }
                }.start()
            }
            "pickImage", "pickMedia" -> {
                pendingPick?.success(null)
                pendingPick = result
                pickKind = if (call.method == "pickImage") "wallpaper" else (call.argument<String>("kind") ?: "image")
                val i = Intent(Intent.ACTION_OPEN_DOCUMENT)
                i.addCategory(Intent.CATEGORY_OPENABLE)
                i.type = if (pickKind == "video") "video/*" else "image/*"
                @Suppress("DEPRECATION")
                activity.startActivityForResult(i, reqPick)
            }
            else -> result.notImplemented()
        }
    }

    private fun openPanel(name: String) {
        val action = when (name) {
            "wifi" -> if (Build.VERSION.SDK_INT >= 29) Settings.Panel.ACTION_INTERNET_CONNECTIVITY else Settings.ACTION_WIFI_SETTINGS
            "internet" -> if (Build.VERSION.SDK_INT >= 29) Settings.Panel.ACTION_INTERNET_CONNECTIVITY else Settings.ACTION_WIRELESS_SETTINGS
            "bluetooth" -> Settings.ACTION_BLUETOOTH_SETTINGS
            "airplane" -> Settings.ACTION_AIRPLANE_MODE_SETTINGS
            "display" -> Settings.ACTION_DISPLAY_SETTINGS
            "sound" -> Settings.ACTION_SOUND_SETTINGS
            "nfc" -> Settings.ACTION_NFC_SETTINGS
            "location" -> Settings.ACTION_LOCATION_SOURCE_SETTINGS
            "volume" -> if (Build.VERSION.SDK_INT >= 29) Settings.Panel.ACTION_VOLUME else Settings.ACTION_SOUND_SETTINGS
            "dnd" -> "android.settings.ZEN_MODE_SETTINGS"
            else -> Settings.ACTION_SETTINGS
        }
        val i = Intent(action)
        i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        activity.startActivity(i)
    }

    /** Called from MainActivity.onActivityResult. */
    fun handleResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode != reqPick) return false
        val res = pendingPick
        pendingPick = null
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null || res == null) {
            res?.success(null)
            return true
        }
        Thread {
            var path: String? = null
            try {
              if (pickKind == "video") {
                val f = File(activity.filesDir, "media_" + System.currentTimeMillis() + ".mp4")
                activity.contentResolver.openInputStream(uri)?.use { ins -> FileOutputStream(f).use { out -> ins.copyTo(out) } }
                path = f.absolutePath
              } else {
                val opts = BitmapFactory.Options()
                opts.inJustDecodeBounds = true
                activity.contentResolver.openInputStream(uri)?.use { BitmapFactory.decodeStream(it, null, opts) }
                var sample = 1
                val longest = Math.max(opts.outWidth, opts.outHeight)
                val maxSide = if (pickKind == "wallpaper") 2600 else 1400
                while (longest / sample > maxSide) sample *= 2
                val o2 = BitmapFactory.Options()
                o2.inSampleSize = sample
                val bmp = activity.contentResolver.openInputStream(uri)?.use {
                    BitmapFactory.decodeStream(it, null, o2)
                }
                if (bmp != null) {
                    val prefix = if (pickKind == "wallpaper") "wallpaper_" else "media_"
                    val f = File(activity.filesDir, prefix + System.currentTimeMillis() + ".jpg")
                    FileOutputStream(f).use { bmp.compress(Bitmap.CompressFormat.JPEG, if (pickKind == "wallpaper") 92 else 85, it) }
                    if (pickKind == "wallpaper") {
                        activity.filesDir.listFiles()?.forEach {
                            if (it.name.startsWith("wallpaper_") && it.absolutePath != f.absolutePath) it.delete()
                        }
                    }
                    path = f.absolutePath
                }
              }
            } catch (_: Throwable) {
            }
            activity.runOnUiThread { res.success(path) }
        }.start()
        return true
    }
}
