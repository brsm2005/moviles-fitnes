package com.tuinstituto.fitness_tracker

import android.Manifest
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.content.pm.ServiceInfo
import android.media.AudioAttributes
import android.media.RingtoneManager
import android.os.Build
import android.os.IBinder
import android.os.PowerManager
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.app.ServiceCompat
import androidx.core.content.ContextCompat

/**
 * Servicio en primer plano (Foreground Service) que mantiene vivos los sensores
 * de actividad y el rastreo GPS en segundo plano, mostrando una notificación
 * persistente y enviando alertas de actividad y caídas como notificaciones.
 */
class FitnessBackgroundService : Service() {

    companion object {
        const val CHANNEL_BACKGROUND_ID = "fitness_background_channel"
        const val CHANNEL_ACTIVITY_ALERTS_ID = "fitness_activity_alerts_channel"
        const val CHANNEL_FALL_ALERTS_ID = "fitness_fall_alerts_alarm_channel"

        const val FOREGROUND_NOTIFICATION_ID = 1001
        const val ACTIVITY_ALERT_NOTIFICATION_ID = 1002
        const val FALL_ALERT_NOTIFICATION_ID = 1003

        const val ACTION_START = "com.tuinstituto.fitness_tracker.action.START_BACKGROUND"
        const val ACTION_UPDATE = "com.tuinstituto.fitness_tracker.action.UPDATE_BACKGROUND"
        const val ACTION_STOP = "com.tuinstituto.fitness_tracker.action.STOP_BACKGROUND"
        const val ACTION_ACKNOWLEDGE_FALL =
            "com.tuinstituto.fitness_tracker.action.ACKNOWLEDGE_FALL"

        const val EXTRA_TITLE = "extra_title"
        const val EXTRA_BODY = "extra_body"
        const val EXTRA_INCLUDE_LOCATION = "extra_include_location"

        private const val WAKE_LOCK_TAG = "FitnessTracker::BackgroundMonitoringWakeLock"

        @Volatile
        var isRunning: Boolean = false
            private set

        @Volatile
        var isLocationActive: Boolean = false
            private set

        fun ensureNotificationChannels(context: Context) {
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
            val manager =
                context.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
                    ?: return

            val backgroundChannel = NotificationChannel(
                CHANNEL_BACKGROUND_ID,
                "Monitoreo en segundo plano",
                NotificationManager.IMPORTANCE_LOW
            ).apply {
                description =
                    "Notificación persistente mientras los sensores o el recorrido están activos en segundo plano."
                setShowBadge(false)
            }

            val activityChannel = NotificationChannel(
                CHANNEL_ACTIVITY_ALERTS_ID,
                "Alertas de actividad",
                NotificationManager.IMPORTANCE_DEFAULT
            ).apply {
                description =
                    "Avisos cuando se detecta un cambio de actividad física en segundo plano."
                enableVibration(true)
            }

            val alarmAudioAttributes = AudioAttributes.Builder()
                .setUsage(AudioAttributes.USAGE_ALARM)
                .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                .build()
            val alarmSoundUri =
                RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM)
                    ?: RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION)

            val fallChannel = NotificationChannel(
                CHANNEL_FALL_ALERTS_ID,
                "Alertas de caída (SOS)",
                NotificationManager.IMPORTANCE_HIGH
            ).apply {
                description =
                    "Alertas críticas e inmediatas al 100% de volumen cuando se detecta una posible caída."
                enableVibration(true)
                enableLights(true)
                setSound(alarmSoundUri, alarmAudioAttributes)
                lockscreenVisibility = Notification.VISIBILITY_PUBLIC
            }

            manager.createNotificationChannel(backgroundChannel)
            manager.createNotificationChannel(activityChannel)
            manager.createNotificationChannel(fallChannel)
        }

        fun hasNotificationPermission(context: Context): Boolean {
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) return true
            return ContextCompat.checkSelfPermission(
                context,
                Manifest.permission.POST_NOTIFICATIONS
            ) == PackageManager.PERMISSION_GRANTED
        }

        fun buildMainActivityPendingIntent(context: Context): PendingIntent {
            val openIntent = Intent(context, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
            }
            val flags = PendingIntent.FLAG_UPDATE_CURRENT or
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                    PendingIntent.FLAG_IMMUTABLE
                } else {
                    0
                }
            return PendingIntent.getActivity(context, 0, openIntent, flags)
        }

        fun showActivityAlertNotification(
            context: Context,
            title: String,
            body: String
        ): Boolean {
            ensureNotificationChannels(context)
            if (!hasNotificationPermission(context)) return false

            val notification = NotificationCompat.Builder(context, CHANNEL_ACTIVITY_ALERTS_ID)
                .setSmallIcon(R.mipmap.ic_launcher)
                .setContentTitle(title)
                .setContentText(body)
                .setStyle(NotificationCompat.BigTextStyle().bigText(body))
                .setPriority(NotificationCompat.PRIORITY_DEFAULT)
                .setCategory(NotificationCompat.CATEGORY_STATUS)
                .setAutoCancel(true)
                .setOnlyAlertOnce(false)
                .setContentIntent(buildMainActivityPendingIntent(context))
                .build()

            return try {
                NotificationManagerCompat.from(context)
                    .notify(ACTIVITY_ALERT_NOTIFICATION_ID, notification)
                true
            } catch (_: SecurityException) {
                false
            }
        }

        fun showFallAlertNotification(
            context: Context,
            title: String,
            body: String,
            urgent: Boolean
        ): Boolean {
            ensureNotificationChannels(context)
            AlertAudioController.ensureMaxAlertVolume(context)
            if (!hasNotificationPermission(context)) return false

            val ackIntent = Intent(context, FallAlertActionReceiver::class.java).apply {
                action = ACTION_ACKNOWLEDGE_FALL
            }
            val ackFlags = PendingIntent.FLAG_UPDATE_CURRENT or
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                    PendingIntent.FLAG_IMMUTABLE
                } else {
                    0
                }
            val ackPendingIntent = PendingIntent.getBroadcast(
                context,
                FALL_ALERT_NOTIFICATION_ID,
                ackIntent,
                ackFlags
            )

            val contentIntent = buildMainActivityPendingIntent(context)

            val notification = NotificationCompat.Builder(context, CHANNEL_FALL_ALERTS_ID)
                .setSmallIcon(R.mipmap.ic_launcher)
                .setContentTitle(title)
                .setContentText(body)
                .setStyle(NotificationCompat.BigTextStyle().bigText(body))
                .setPriority(NotificationCompat.PRIORITY_MAX)
                .setCategory(NotificationCompat.CATEGORY_ALARM)
                .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
                .setOngoing(true)
                .setAutoCancel(false)
                .setContentIntent(contentIntent)
                .setDefaults(NotificationCompat.DEFAULT_ALL)
                .addAction(
                    0,
                    "Sí, estoy bien",
                    ackPendingIntent
                )
                .apply {
                    if (urgent) {
                        setVibrate(longArrayOf(0, 400, 200, 400, 200, 500))
                    }
                }
                .build()

            return try {
                NotificationManagerCompat.from(context)
                    .notify(FALL_ALERT_NOTIFICATION_ID, notification)
                true
            } catch (_: SecurityException) {
                false
            }
        }

        fun cancelFallAlertNotification(context: Context) {
            try {
                NotificationManagerCompat.from(context).cancel(FALL_ALERT_NOTIFICATION_ID)
            } catch (_: Throwable) {
                // Ignorar si no existe notificación activa.
            }
        }
    }

    private var wakeLock: PowerManager.WakeLock? = null

    override fun onCreate() {
        super.onCreate()
        ensureNotificationChannels(this)
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val action = intent?.action ?: ACTION_START
        if (action == ACTION_STOP) {
            stopMonitoringService()
            return START_NOT_STICKY
        }

        val title = intent?.getStringExtra(EXTRA_TITLE)?.takeIf { it.isNotBlank() }
            ?: "Fitness Tracker activo"
        val body = intent?.getStringExtra(EXTRA_BODY)?.takeIf { it.isNotBlank() }
            ?: "Monitoreando sensores en segundo plano"
        val includeLocation = intent?.getBooleanExtra(EXTRA_INCLUDE_LOCATION, false) ?: false

        val notification = buildForegroundNotification(title, body)
        val serviceType = resolveForegroundServiceType(includeLocation)

        try {
            ServiceCompat.startForeground(
                this,
                FOREGROUND_NOTIFICATION_ID,
                notification,
                serviceType
            )
            acquireWakeLock()
            isRunning = true
            isLocationActive = includeLocation
        } catch (_: Throwable) {
            stopMonitoringService()
            return START_NOT_STICKY
        }

        return START_STICKY
    }

    override fun onDestroy() {
        releaseWakeLock()
        isRunning = false
        isLocationActive = false
        super.onDestroy()
    }

    override fun onBind(intent: Intent?): IBinder? = null

    private fun stopMonitoringService() {
        releaseWakeLock()
        isRunning = false
        isLocationActive = false
        try {
            ServiceCompat.stopForeground(this, ServiceCompat.STOP_FOREGROUND_REMOVE)
        } catch (_: Throwable) {
            // Ignorar si el servicio aún no había llamado startForeground.
        }
        stopSelf()
    }

    private fun buildForegroundNotification(title: String, body: String): Notification {
        ensureNotificationChannels(this)
        return NotificationCompat.Builder(this, CHANNEL_BACKGROUND_ID)
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle(title)
            .setContentText(body)
            .setStyle(NotificationCompat.BigTextStyle().bigText(body))
            .setOngoing(true)
            .setSilent(true)
            .setOnlyAlertOnce(true)
            .setPriority(NotificationCompat.PRIORITY_LOW)
            .setCategory(NotificationCompat.CATEGORY_SERVICE)
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
            .setContentIntent(buildMainActivityPendingIntent(this))
            .build()
    }

    private fun resolveForegroundServiceType(includeLocation: Boolean): Int {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) {
            return 0
        }

        var type = 0
        val hasFineLocation = ContextCompat.checkSelfPermission(
            this,
            Manifest.permission.ACCESS_FINE_LOCATION
        ) == PackageManager.PERMISSION_GRANTED
        val hasCoarseLocation = ContextCompat.checkSelfPermission(
            this,
            Manifest.permission.ACCESS_COARSE_LOCATION
        ) == PackageManager.PERMISSION_GRANTED

        if (includeLocation && (hasFineLocation || hasCoarseLocation)) {
            type = type or ServiceInfo.FOREGROUND_SERVICE_TYPE_LOCATION
        }

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            val hasActivityRecognition = ContextCompat.checkSelfPermission(
                this,
                Manifest.permission.ACTIVITY_RECOGNITION
            ) == PackageManager.PERMISSION_GRANTED
            val hasBodySensors = ContextCompat.checkSelfPermission(
                this,
                Manifest.permission.BODY_SENSORS
            ) == PackageManager.PERMISSION_GRANTED

            if (hasActivityRecognition || hasBodySensors) {
                type = type or ServiceInfo.FOREGROUND_SERVICE_TYPE_HEALTH
            }

            if (type == 0) {
                type = ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE
            }
        }

        return type
    }

    private fun acquireWakeLock() {
        try {
            if (wakeLock?.isHeld == true) return
            val powerManager = getSystemService(Context.POWER_SERVICE) as? PowerManager ?: return
            wakeLock = powerManager.newWakeLock(
                PowerManager.PARTIAL_WAKE_LOCK,
                WAKE_LOCK_TAG
            ).apply {
                setReferenceCounted(false)
                acquire()
            }
        } catch (_: Throwable) {
            // No interrumpir el servicio si el dispositivo restringe wake locks.
        }
    }

    private fun releaseWakeLock() {
        try {
            if (wakeLock?.isHeld == true) {
                wakeLock?.release()
            }
        } catch (_: Throwable) {
            // Ignorar si ya fue liberado.
        } finally {
            wakeLock = null
        }
    }
}
