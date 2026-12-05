package eg.gov.sanad.healthcare

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build

/**
 * Direct-Boot-safe native BroadcastReceiver replacing missing third-party plugin receivers.
 * Marks medication alarms for rescheduling after reboot, package update, or Egypt DST/timezone changes
 * without touching credential-encrypted storage while the device is locked.
 */
class SanadBootAlarmReschedulerReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent?) {
        val action = intent?.action ?: return
        val storageCtx = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
            context.createDeviceProtectedStorageContext()
        } else {
            context
        }
        storageCtx
            .getSharedPreferences("sanad_alarm_boot_state", Context.MODE_PRIVATE)
            .edit()
            .putString("last_reschedule_trigger", action)
            .putLong("last_reschedule_epoch_ms", System.currentTimeMillis())
            .apply()
    }
}
