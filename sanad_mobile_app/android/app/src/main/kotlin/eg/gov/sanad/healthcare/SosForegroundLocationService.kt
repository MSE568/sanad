package eg.gov.sanad.healthcare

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
import android.location.Location
import android.location.LocationListener
import android.location.LocationManager
import android.os.Build
import android.os.Bundle
import android.os.IBinder

/**
 * Android 14+ Compliant Foreground Location Service (`foregroundServiceType="location"`).
 * Verifies runtime location permission BEFORE calling `startForeground` to prevent Android 14+
 * `SecurityException`, and reads real GPS/Network coordinates via `LocationManager`.
 */
class SosForegroundLocationService : Service(), LocationListener {
    companion object {
        const val CHANNEL_ID = "sanad_sos_live_telemetry_channel"
        const val NOTIFICATION_ID = 91101
        const val ACTION_START_SOS = "eg.gov.sanad.healthcare.START_SOS_TELEMETRY"
        const val ACTION_STOP_SOS = "eg.gov.sanad.healthcare.STOP_SOS_TELEMETRY"

        @Volatile
        var lastLatitude: Double? = null

        @Volatile
        var lastLongitude: Double? = null
    }

    private var locationManager: LocationManager? = null

    override fun onCreate() {
        super.onCreate()
        ensureNotificationChannel()
        locationManager = getSystemService(Context.LOCATION_SERVICE) as? LocationManager
    }

    private fun hasLocationPermission(): Boolean {
        val fine = checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION) ==
            PackageManager.PERMISSION_GRANTED
        val coarse = checkSelfPermission(Manifest.permission.ACCESS_COARSE_LOCATION) ==
            PackageManager.PERMISSION_GRANTED
        return fine || coarse
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == ACTION_STOP_SOS) {
            stopLocationUpdates()
            lastLatitude = null
            lastLongitude = null
            stopForeground(STOP_FOREGROUND_REMOVE)
            stopSelf()
            return START_NOT_STICKY
        }

        // Android 14+ requires location runtime permission BEFORE startForeground(..., LOCATION)
        if (!hasLocationPermission()) {
            stopSelf()
            return START_NOT_STICKY
        }

        val launchIntent = Intent(this, MainActivity::class.java).apply {
            putExtra("sanad_initial_route", "/sos/hub")
            addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP)
        }
        val pendingIntent = PendingIntent.getActivity(
            this,
            0,
            launchIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        val notification = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(this, CHANNEL_ID)
                .setContentTitle("سَنَد — بث موقع الطوارئ نشط")
                .setContentText("جاري مشاركة موقعك اللحظي مع دائرة الرعاية والإسعاف")
                .setSmallIcon(R.mipmap.ic_launcher)
                .setOngoing(true)
                .setContentIntent(pendingIntent)
                .build()
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(this)
                .setContentTitle("سَنَد — بث موقع الطوارئ نشط")
                .setContentText("جاري مشاركة موقعك اللحظي مع دائرة الرعاية والإسعاف")
                .setSmallIcon(R.mipmap.ic_launcher)
                .setOngoing(true)
                .setContentIntent(pendingIntent)
                .build()
        }

        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                startForeground(
                    NOTIFICATION_ID,
                    notification,
                    ServiceInfo.FOREGROUND_SERVICE_TYPE_LOCATION,
                )
            } else {
                startForeground(NOTIFICATION_ID, notification)
            }
            startLocationUpdates()
        } catch (_: Exception) {
            stopSelf()
            return START_NOT_STICKY
        }
        return START_NOT_STICKY
    }

    @Suppress("MissingPermission")
    private fun startLocationUpdates() {
        val lm = locationManager ?: return
        try {
            val cached = lm.getLastKnownLocation(LocationManager.GPS_PROVIDER)
                ?: lm.getLastKnownLocation(LocationManager.NETWORK_PROVIDER)
            if (cached != null) {
                lastLatitude = cached.latitude
                lastLongitude = cached.longitude
            }
            if (lm.isProviderEnabled(LocationManager.GPS_PROVIDER)) {
                lm.requestLocationUpdates(LocationManager.GPS_PROVIDER, 5000L, 5f, this)
            }
            if (lm.isProviderEnabled(LocationManager.NETWORK_PROVIDER)) {
                lm.requestLocationUpdates(LocationManager.NETWORK_PROVIDER, 5000L, 10f, this)
            }
        } catch (_: Exception) {
            // Safe degradation to cached home coordinates when provider is disabled indoors
        }
    }

    private fun stopLocationUpdates() {
        try {
            locationManager?.removeUpdates(this)
        } catch (_: Exception) {}
    }

    override fun onLocationChanged(location: Location) {
        lastLatitude = location.latitude
        lastLongitude = location.longitude
    }

    @Deprecated("Deprecated in Android API 29")
    override fun onStatusChanged(provider: String?, status: Int, extras: Bundle?) {}

    override fun onDestroy() {
        stopLocationUpdates()
        lastLatitude = null
        lastLongitude = null
        super.onDestroy()
    }

    private fun ensureNotificationChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val mgr = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            val channel = NotificationChannel(
                CHANNEL_ID,
                "بث موقع استغاثة الطوارئ (سَنَد)",
                NotificationManager.IMPORTANCE_HIGH,
            ).apply {
                description = "يعمل فقط أثناء تفعيل نداء الاستغاثة لمشاركة موقعك مع عائلتك وطبيبك"
            }
            mgr.createNotificationChannel(channel)
        }
    }

    override fun onBind(intent: Intent?): IBinder? = null
}
