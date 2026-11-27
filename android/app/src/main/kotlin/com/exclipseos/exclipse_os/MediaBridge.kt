package com.exclipseos.exclipse_os

import android.app.Activity
import android.content.ComponentName
import android.graphics.Bitmap
import android.media.MediaMetadata
import android.media.session.MediaController
import android.media.session.MediaSessionManager
import android.media.session.PlaybackState
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream

/** Real media-session bridge. Needs Notification Access to see other apps' sessions. */
class MediaBridge(private val activity: Activity, messenger: BinaryMessenger) {
    private var sink: EventChannel.EventSink? = null
    private val handler = Handler(Looper.getMainLooper())
    private var controller: MediaController? = null
    private var manager: MediaSessionManager? = null
    private var lastTrackKey: String? = null
    private val component = ComponentName(activity, ExclipseNotificationService::class.java)

    private val callback = object : MediaController.Callback() {
        override fun onPlaybackStateChanged(state: PlaybackState?) = push(false)
        override fun onMetadataChanged(metadata: MediaMetadata?) = push(true)
        override fun onSessionDestroyed() {
            pickController()
        }
    }

    private val sessionsListener =
        MediaSessionManager.OnActiveSessionsChangedListener { list -> pickFrom(list) }

    private val ticker = object : Runnable {
        override fun run() {
            if (controller?.playbackState?.state == PlaybackState.STATE_PLAYING) push(false)
            handler.postDelayed(this, 1000)
        }
    }

    init {
        MethodChannel(messenger, "exclipseos/media").setMethodCallHandler { call, result ->
            when (call.method) {
                "playPause" -> {
                    val c = controller
                    if (c != null) {
                        if (c.playbackState?.state == PlaybackState.STATE_PLAYING) c.transportControls.pause()
                        else c.transportControls.play()
                    }
                    result.success(null)
                }
                "next" -> {
                    controller?.transportControls?.skipToNext()
                    result.success(null)
                }
                "previous" -> {
                    controller?.transportControls?.skipToPrevious()
                    result.success(null)
                }
                "seek" -> {
                    val ms = call.argument<Number>("positionMs")?.toLong() ?: 0L
                    controller?.transportControls?.seekTo(ms)
                    result.success(null)
                }
                "refresh" -> {
                    attach()
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
        EventChannel(messenger, "exclipseos/media/events").setStreamHandler(
            object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    sink = events
                    attach()
                    handler.removeCallbacks(ticker)
                    handler.postDelayed(ticker, 1000)
                }

                override fun onCancel(arguments: Any?) {
                    sink = null
                    handler.removeCallbacks(ticker)
                    manager?.removeOnActiveSessionsChangedListener(sessionsListener)
                    controller?.unregisterCallback(callback)
                }
            }
        )
    }

    private fun attach() {
        try {
            val m = activity.getSystemService(Activity.MEDIA_SESSION_SERVICE) as MediaSessionManager
            manager = m
            m.removeOnActiveSessionsChangedListener(sessionsListener)
            m.addOnActiveSessionsChangedListener(sessionsListener, component)
            pickFrom(m.getActiveSessions(component))
        } catch (e: SecurityException) {
            // Notification access not granted yet.
        } catch (e: Exception) {
        }
    }

    private fun pickController() {
        try {
            pickFrom(manager?.getActiveSessions(component))
        } catch (_: Exception) {
        }
    }

    private fun pickFrom(list: List<MediaController>?) {
        controller?.unregisterCallback(callback)
        val best = list?.firstOrNull { it.playbackState?.state == PlaybackState.STATE_PLAYING }
            ?: list?.firstOrNull()
        controller = best
        best?.registerCallback(callback)
        lastTrackKey = null
        push(true)
    }

    private fun push(withArt: Boolean) {
        val s = sink ?: return
        val c = controller
        if (c == null) {
            s.success(mapOf("none" to true))
            return
        }
        val md = c.metadata
        val ps = c.playbackState
        val title = md?.getString(MediaMetadata.METADATA_KEY_TITLE) ?: ""
        val artist = md?.getString(MediaMetadata.METADATA_KEY_ARTIST)
            ?: md?.getString(MediaMetadata.METADATA_KEY_ALBUM_ARTIST) ?: ""
        val key = c.packageName + "|" + title + "|" + artist
        val newTrack = key != lastTrackKey
        lastTrackKey = key
        var art: ByteArray? = null
        if (withArt || newTrack) {
            val bmp: Bitmap? = md?.getBitmap(MediaMetadata.METADATA_KEY_ALBUM_ART)
                ?: md?.getBitmap(MediaMetadata.METADATA_KEY_ART)
                ?: md?.getBitmap(MediaMetadata.METADATA_KEY_DISPLAY_ICON)
            if (bmp != null) {
                val scaled = Bitmap.createScaledBitmap(bmp, 160, 160, true)
                val bos = ByteArrayOutputStream()
                scaled.compress(Bitmap.CompressFormat.JPEG, 85, bos)
                art = bos.toByteArray()
            }
        }
        var pos = ps?.position ?: 0L
        if (ps != null && ps.state == PlaybackState.STATE_PLAYING) {
            val delta = android.os.SystemClock.elapsedRealtime() - ps.lastPositionUpdateTime
            pos += (delta * ps.playbackSpeed).toLong()
        }
        val map = HashMap<String, Any?>()
        map["packageName"] = c.packageName
        map["title"] = title
        map["artist"] = artist
        map["playing"] = ps?.state == PlaybackState.STATE_PLAYING
        map["durationMs"] = md?.getLong(MediaMetadata.METADATA_KEY_DURATION) ?: 0L
        map["positionMs"] = pos
        map["trackKey"] = key
        map["artwork"] = art
        s.success(map)
    }
}
