package eg.gov.sanad.healthcare

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.view.WindowManager
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterFragmentActivity() {
    companion object {
        private const val BIOMETRIC_CHANNEL = "eg.gov.sanad/biometric_keystore"
        private const val SOS_SERVICE_CHANNEL = "eg.gov.sanad/sos_foreground_service"
        private const val HEALTH_CONNECT_CHANNEL = "eg.gov.sanad/health_connect"
        private const val ALARM_BOOT_CHANNEL = "eg.gov.sanad/alarm_boot_state"
        private const val HEALTH_CONNECT_PERMISSION_REQUEST = 9140
    }

    private var pendingWidgetRoute: String? = null
    private var sosMethodChannel: MethodChannel? = null
    private var pendingHealthConnectResult: MethodChannel.Result? = null

    private fun applySosLockScreenVisibility(intent: Intent?) {
        val route = intent?.getStringExtra("sanad_initial_route") ?: ""
        val isSosLaunch = route.startsWith("/sos")
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
            setShowWhenLocked(isSosLaunch)
            setTurnScreenOn(isSosLaunch)
        } else {
            @Suppress("DEPRECATION")
            if (isSosLaunch) {
                window.addFlags(
                    WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or
                        WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON,
                )
            } else {
                window.clearFlags(
                    WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or
                        WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON,
                )
            }
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        applySosLockScreenVisibility(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        applySosLockScreenVisibility(intent)
        val route = intent.getStringExtra("sanad_initial_route")
        pendingWidgetRoute = route
        if (!route.isNullOrBlank()) {
            sosMethodChannel?.invokeMethod("onWidgetSosRoute", route)
        }
    }

    override fun onDestroy() {
        sosMethodChannel = null
        pendingHealthConnectResult = null
        super.onDestroy()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        pendingWidgetRoute = intent?.getStringExtra("sanad_initial_route")

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, BIOMETRIC_CHANNEL)
            .setMethodCallHandler { call, result ->
                try {
                    when (call.method) {
                        "isHardwareBiometricAvailable" -> {
                            result.success(BiometricKeystoreHelper.isHardwareBiometricSupported(this))
                        }
                        "enrollBiometricPublicKey" -> {
                            result.success(BiometricKeystoreHelper.ensureKeyPairAndExportSpkiBase64(this))
                        }
                        "signChallengeNonce" -> {
                            val nonce = call.argument<String>("nonce") ?: ""
                            if (nonce.isBlank()) {
                                result.error("EMPTY_NONCE", "Challenge nonce cannot be empty", null)
                            } else {
                                BiometricKeystoreHelper.signChallengeNonceWithPrompt(
                                    activity = this,
                                    nonce = nonce,
                                    onSuccess = { signed -> result.success(signed["signature_base64"]) },
                                    onError = { code, message -> result.error(code, message, null) },
                                )
                            }
                        }
                        "signChallengeNonceDetailed" -> {
                            val nonce = call.argument<String>("nonce") ?: ""
                            if (nonce.isBlank()) {
                                result.error("EMPTY_NONCE", "Challenge nonce cannot be empty", null)
                            } else {
                                BiometricKeystoreHelper.signChallengeNonceWithPrompt(
                                    activity = this,
                                    nonce = nonce,
                                    onSuccess = { signed -> result.success(signed) },
                                    onError = { code, message -> result.error(code, message, null) },
                                )
                            }
                        }
                        else -> result.notImplemented()
                    }
                } catch (e: SecurityException) {
                    result.error("BIOMETRIC_AUTH_REQUIRED", e.message, null)
                } catch (e: Exception) {
                    result.error("KEYSTORE_ERROR", e.message, null)
                }
            }

        val sosChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, SOS_SERVICE_CHANNEL)
        sosMethodChannel = sosChannel
        sosChannel.setMethodCallHandler { call, result ->
            when (call.method) {
                "startSosLocationForegroundService" -> {
                    val hasLocPerm =
                        checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION) == PackageManager.PERMISSION_GRANTED ||
                            checkSelfPermission(Manifest.permission.ACCESS_COARSE_LOCATION) == PackageManager.PERMISSION_GRANTED
                    if (!hasLocPerm) {
                        result.success(false)
                        return@setMethodCallHandler
                    }
                    val svc = Intent(this, SosForegroundLocationService::class.java).apply {
                        action = SosForegroundLocationService.ACTION_START_SOS
                    }
                    val started = try {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                            startForegroundService(svc)
                        } else {
                            startService(svc)
                        }
                        true
                    } catch (_: Exception) {
                        false
                    }
                    result.success(started)
                }
                "stopSosLocationForegroundService" -> {
                    val svc = Intent(this, SosForegroundLocationService::class.java)
                    stopService(svc)
                    result.success(true)
                }
                "getLastNativeSosLocation" -> {
                    val lat = SosForegroundLocationService.lastLatitude
                    val lng = SosForegroundLocationService.lastLongitude
                    if (lat != null && lng != null) {
                        result.success(mapOf("latitude" to lat, "longitude" to lng))
                    } else {
                        result.success(null)
                    }
                }
                "consumeInitialSosRoute" -> {
                    val route = pendingWidgetRoute
                    pendingWidgetRoute = null
                    result.success(route)
                }
                "placeDirectPhoneCall" -> {
                    val rawNumber = call.argument<String>("phoneNumber") ?: ""
                    val cleaned = rawNumber.replace(Regex("[^0-9+*#]"), "")
                    if (cleaned.isEmpty()) {
                        result.success("FAILED")
                        return@setMethodCallHandler
                    }
                    val telUri = Uri.parse("tel:$cleaned")
                    val hasCallPerm =
                        checkSelfPermission(Manifest.permission.CALL_PHONE) == PackageManager.PERMISSION_GRANTED
                    if (hasCallPerm) {
                        val callIntent = Intent(Intent.ACTION_CALL, telUri).apply {
                            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        }
                        if (callIntent.resolveActivity(packageManager) != null) {
                            try {
                                startActivity(callIntent)
                                result.success("CALL_PLACED")
                                return@setMethodCallHandler
                            } catch (_: SecurityException) {
                                // Some Android OEMs restrict ACTION_CALL on emergency short codes (e.g. 123);
                                // fall through cleanly to ACTION_DIAL.
                            } catch (_: Exception) {
                            }
                        }
                    }
                    val dialIntent = Intent(Intent.ACTION_DIAL, telUri).apply {
                        addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    }
                    if (dialIntent.resolveActivity(packageManager) != null) {
                        try {
                            startActivity(dialIntent)
                            result.success("DIAL_OPENED")
                        } catch (_: Exception) {
                            result.success("FAILED")
                        }
                    } else {
                        result.success("FAILED")
                    }
                }
                else -> result.notImplemented()
            }
        }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, HEALTH_CONNECT_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "isHealthPlatformAvailable" -> {
                        val hasApp = runCatching {
                            packageManager.getPackageInfo("com.google.android.apps.healthdata", 0)
                            true
                        }.getOrDefault(false)
                        result.success(Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE || hasApp)
                    }
                    "requestReadPermissions" -> {
                        val perms = (call.argument<List<String>>("permissions") ?: emptyList()).toTypedArray()
                        if (perms.isEmpty() || Build.VERSION.SDK_INT < Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
                            result.success(false)
                        } else {
                            val allGranted = perms.all { checkSelfPermission(it) == PackageManager.PERMISSION_GRANTED }
                            if (allGranted) {
                                result.success(true)
                            } else if (pendingHealthConnectResult != null) {
                                result.success(false)
                            } else {
                                pendingHealthConnectResult = result
                                try {
                                    requestPermissions(perms, HEALTH_CONNECT_PERMISSION_REQUEST)
                                } catch (_: Exception) {
                                    pendingHealthConnectResult = null
                                    result.success(false)
                                }
                            }
                        }
                    }
                    "fetchRecentWearableVitals" -> {
                        result.success(emptyList<Map<String, Any>>())
                    }
                    else -> result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, ALARM_BOOT_CHANNEL)
            .setMethodCallHandler { call, result ->
                val storageCtx = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                    createDeviceProtectedStorageContext()
                } else {
                    this
                }
                val prefs = storageCtx.getSharedPreferences("sanad_alarm_boot_state", MODE_PRIVATE)
                when (call.method) {
                    "getPendingBootReschedule" -> {
                        val trigger = prefs.getString("last_reschedule_trigger", null)
                        val epochMs = prefs.getLong("last_reschedule_epoch_ms", 0L)
                        if (trigger == null) {
                            result.success(null)
                        } else {
                            result.success(mapOf("trigger" to trigger, "epoch_ms" to epochMs))
                        }
                    }
                    "clearPendingBootReschedule" -> {
                        prefs.edit().clear().apply()
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == HEALTH_CONNECT_PERMISSION_REQUEST) {
            val pending = pendingHealthConnectResult
            pendingHealthConnectResult = null
            val allGranted = grantResults.isNotEmpty() &&
                grantResults.all { it == PackageManager.PERMISSION_GRANTED }
            pending?.success(allGranted)
        }
    }
}
