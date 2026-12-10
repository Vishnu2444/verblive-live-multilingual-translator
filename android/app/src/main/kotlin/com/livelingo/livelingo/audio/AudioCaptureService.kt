package com.livelingo.livelingo.audio

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder
import android.os.PowerManager
import android.util.Log
import androidx.core.app.NotificationCompat
import com.livelingo.livelingo.MainActivity

/**
 * Foreground service required on Android 10+ (and especially Android 14+)
 * for MediaProjection, background microphone access, and continuous live captioning
 * across other mobile applications (YouTube, local video players, etc.).
 */
class AudioCaptureService : Service() {

    companion object {
        private const val TAG = "AudioCaptureService"
        const val ACTION_START = "ACTION_START"
        const val ACTION_STOP = "ACTION_STOP"
        const val EXTRA_MODE = "EXTRA_MODE" // "system" or "mic"

        private const val CHANNEL_ID = "verblive_caption_service"
        private const val CHANNEL_NAME = "VerbLive Live Captions"
        private const val NOTIFICATION_ID = 2001

        @Volatile
        var isSystemForegroundActive: Boolean = false
            private set

        private val readyLock = Any()
        private val pendingReadyCallbacks = mutableListOf<() -> Unit>()
        private val mainHandler = android.os.Handler(android.os.Looper.getMainLooper())

        fun runWhenSystemForegroundReady(callback: () -> Unit) {
            synchronized(readyLock) {
                if (isSystemForegroundActive) {
                    mainHandler.post(callback)
                } else {
                    pendingReadyCallbacks.add(callback)
                }
            }
        }

        private fun notifySystemForegroundReady() {
            val callbacks: List<() -> Unit>
            synchronized(readyLock) {
                isSystemForegroundActive = true
                callbacks = pendingReadyCallbacks.toList()
                pendingReadyCallbacks.clear()
            }
            for (cb in callbacks) {
                mainHandler.post(cb)
            }
        }

        fun startService(context: Context, mode: String) {
            if (mode == "system") {
                synchronized(readyLock) {
                    isSystemForegroundActive = false
                }
            }
            val intent = Intent(context, AudioCaptureService::class.java).apply {
                action = ACTION_START
                putExtra(EXTRA_MODE, mode)
            }
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                context.startForegroundService(intent)
            } else {
                context.startService(intent)
            }
        }

        fun stopService(context: Context) {
            synchronized(readyLock) {
                isSystemForegroundActive = false
                pendingReadyCallbacks.clear()
            }
            val intent = Intent(context, AudioCaptureService::class.java).apply {
                action = ACTION_STOP
            }
            context.stopService(intent)
        }
    }

    private var wakeLock: PowerManager.WakeLock? = null

    override fun onCreate() {
        super.onCreate()
        createNotificationChannel()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_STOP -> {
                synchronized(readyLock) {
                    isSystemForegroundActive = false
                }
                releaseWakeLock()
                stopForeground(STOP_FOREGROUND_REMOVE)
                stopSelf()
                return START_NOT_STICKY
            }
            ACTION_START -> {
                acquireWakeLock()
                val mode = intent.getStringExtra(EXTRA_MODE) ?: "mic"
                val notification = buildNotification(mode)

                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                    val serviceType = if (mode == "system") {
                        ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PROJECTION
                    } else {
                        ServiceInfo.FOREGROUND_SERVICE_TYPE_MICROPHONE
                    }
                    startForeground(NOTIFICATION_ID, notification, serviceType)
                } else {
                    startForeground(NOTIFICATION_ID, notification)
                }

                if (mode == "system") {
                    notifySystemForegroundReady()
                }
            }
        }
        return START_STICKY
    }

    private fun acquireWakeLock() {
        if (wakeLock == null) {
            try {
                val powerManager = getSystemService(Context.POWER_SERVICE) as PowerManager
                wakeLock = powerManager.newWakeLock(
                    PowerManager.PARTIAL_WAKE_LOCK,
                    "VerbLive:BackgroundAudioCapture"
                ).apply {
                    setReferenceCounted(false)
                    acquire(60 * 60 * 1000L) // 60 minutes
                }
                Log.d(TAG, "Acquired partial WakeLock for background processing")
            } catch (e: Exception) {
                Log.w(TAG, "Failed to acquire WakeLock", e)
            }
        }
    }

    private fun releaseWakeLock() {
        try {
            if (wakeLock?.isHeld == true) {
                wakeLock?.release()
                Log.d(TAG, "Released WakeLock")
            }
        } catch (e: Exception) {
            // ignore
        }
        wakeLock = null
    }

    override fun onDestroy() {
        synchronized(readyLock) {
            isSystemForegroundActive = false
            pendingReadyCallbacks.clear()
        }
        releaseWakeLock()
        super.onDestroy()
    }

    override fun onBind(intent: Intent?): IBinder? = null

    private fun createNotificationChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                CHANNEL_ID,
                CHANNEL_NAME,
                NotificationManager.IMPORTANCE_LOW
            ).apply {
                description = "Notifies when VerbLive is actively capturing audio for live captions"
                setShowBadge(false)
            }
            val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            manager.createNotificationChannel(channel)
        }
    }

    private fun buildNotification(mode: String): Notification {
        val pendingIntent = PendingIntent.getActivity(
            this,
            0,
            Intent(this, MainActivity::class.java),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
        )

        val contentText = if (mode == "system") {
            "Capturing app audio for live multilingual captions"
        } else {
            "Capturing video & ambient audio for live captions"
        }

        return NotificationCompat.Builder(this, CHANNEL_ID)
            .setContentTitle("VerbLive Active")
            .setContentText(contentText)
            .setSmallIcon(android.R.drawable.ic_btn_speak_now)
            .setContentIntent(pendingIntent)
            .setOngoing(true)
            .setPriority(NotificationCompat.PRIORITY_LOW)
            .build()
    }
}
