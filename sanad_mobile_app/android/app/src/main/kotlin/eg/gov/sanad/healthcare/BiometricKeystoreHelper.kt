package eg.gov.sanad.healthcare

import android.app.KeyguardManager
import android.content.Context
import android.content.pm.PackageManager
import android.os.Build
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyInfo
import android.security.keystore.KeyPermanentlyInvalidatedException
import android.security.keystore.KeyProperties
import android.security.keystore.UserNotAuthenticatedException
import android.util.Base64
import androidx.biometric.BiometricManager
import androidx.biometric.BiometricPrompt
import androidx.core.content.ContextCompat
import androidx.fragment.app.FragmentActivity
import java.security.KeyFactory
import java.security.KeyPairGenerator
import java.security.KeyStore
import java.security.Signature
import java.security.spec.ECGenParameterSpec
import java.util.concurrent.atomic.AtomicBoolean

/**
 * Hardware-backed AndroidKeyStore ECDSA P-256 (`secp256r1`) key generator and challenge signer.
 * Enforces hardware user authentication when the device has a secure lock screen enrolled (`SANAD_13`).
 */
object BiometricKeystoreHelper {
    private const val ANDROID_KEYSTORE = "AndroidKeyStore"
    private const val KEY_ALIAS = "sanad_ecdsa_p256_biometric_key_v2"
    private val promptInProgress = AtomicBoolean(false)

    fun isHardwareBiometricSupported(context: Context): Boolean {
        val pm = context.packageManager
        val hasSensor = pm.hasSystemFeature(PackageManager.FEATURE_FINGERPRINT) ||
            (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q &&
                (pm.hasSystemFeature(PackageManager.FEATURE_FACE) ||
                    pm.hasSystemFeature(PackageManager.FEATURE_IRIS)))
        val km = context.getSystemService(Context.KEYGUARD_SERVICE) as? KeyguardManager
        val authenticators = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            BiometricManager.Authenticators.BIOMETRIC_STRONG or
                BiometricManager.Authenticators.DEVICE_CREDENTIAL
        } else {
            BiometricManager.Authenticators.BIOMETRIC_WEAK or
                BiometricManager.Authenticators.DEVICE_CREDENTIAL
        }
        val canAuth = BiometricManager.from(context).canAuthenticate(authenticators) ==
            BiometricManager.BIOMETRIC_SUCCESS
        return hasSensor && (km?.isDeviceSecure == true) && canAuth
    }

    fun ensureKeyPairAndExportSpkiBase64(context: Context): Map<String, String> {
        val ks = KeyStore.getInstance(ANDROID_KEYSTORE).apply { load(null) }
        val km = context.getSystemService(Context.KEYGUARD_SERVICE) as? KeyguardManager
        val deviceSecure = km?.isDeviceSecure == true
        var needsGenerate = !ks.containsAlias(KEY_ALIAS)
        if (!needsGenerate) {
            try {
                val entry = ks.getEntry(KEY_ALIAS, null) as? KeyStore.PrivateKeyEntry
                if (entry == null) {
                    needsGenerate = true
                } else {
                    val keyFactory = KeyFactory.getInstance(entry.privateKey.algorithm, ANDROID_KEYSTORE)
                    val keyInfo = keyFactory.getKeySpec(entry.privateKey, KeyInfo::class.java)
                    if (deviceSecure && !keyInfo.isUserAuthenticationRequired) {
                        needsGenerate = true
                    }
                }
            } catch (_: Exception) {
                needsGenerate = true
            }
            if (needsGenerate) {
                runCatching { ks.deleteEntry(KEY_ALIAS) }
            }
        }
        if (needsGenerate) {
            generateKeyPair(context, preferStrongBox = Build.VERSION.SDK_INT >= Build.VERSION_CODES.P)
        }
        val cert = ks.getCertificate(KEY_ALIAS)
            ?: throw IllegalStateException("KEYSTORE_CERTIFICATE_MISSING")
        val pubKeySpkiB64 = Base64.encodeToString(cert.publicKey.encoded, Base64.NO_WRAP)
        return mapOf(
            "biometric_key_id" to KEY_ALIAS,
            "public_key_spki_base64" to pubKeySpkiB64,
        )
    }

    private fun buildSpec(context: Context, strongBox: Boolean): KeyGenParameterSpec {
        val km = context.getSystemService(Context.KEYGUARD_SERVICE) as? KeyguardManager
        val deviceSecure = km?.isDeviceSecure == true
        val builder = KeyGenParameterSpec.Builder(
            KEY_ALIAS,
            KeyProperties.PURPOSE_SIGN or KeyProperties.PURPOSE_VERIFY,
        )
            .setAlgorithmParameterSpec(ECGenParameterSpec("secp256r1"))
            .setDigests(KeyProperties.DIGEST_SHA256)

        if (deviceSecure) {
            builder.setUserAuthenticationRequired(true)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                builder.setUserAuthenticationParameters(
                    30,
                    KeyProperties.AUTH_BIOMETRIC_STRONG or KeyProperties.AUTH_DEVICE_CREDENTIAL,
                )
            } else {
                @Suppress("DEPRECATION")
                builder.setUserAuthenticationValidityDurationSeconds(30)
            }
        }
        if (strongBox && Build.VERSION.SDK_INT >= Build.VERSION_CODES.P &&
            context.packageManager.hasSystemFeature(PackageManager.FEATURE_STRONGBOX_KEYSTORE)
        ) {
            builder.setIsStrongBoxBacked(true)
        }
        return builder.build()
    }

    private fun generateKeyPair(context: Context, preferStrongBox: Boolean) {
        val kpg = KeyPairGenerator.getInstance(KeyProperties.KEY_ALGORITHM_EC, ANDROID_KEYSTORE)
        if (preferStrongBox && Build.VERSION.SDK_INT >= Build.VERSION_CODES.P &&
            context.packageManager.hasSystemFeature(PackageManager.FEATURE_STRONGBOX_KEYSTORE)
        ) {
            try {
                kpg.initialize(buildSpec(context, strongBox = true))
                kpg.generateKeyPair()
                return
            } catch (_: Exception) {
                // Fallback cleanly to TEE AndroidKeyStore when StrongBox rejects auth parameters
            }
        }
        kpg.initialize(buildSpec(context, strongBox = false))
        kpg.generateKeyPair()
    }

    fun signChallengeNonce(context: Context, nonce: String): Map<String, String> {
        require(nonce.isNotBlank()) { "EMPTY_NONCE" }
        val keyMeta = ensureKeyPairAndExportSpkiBase64(context)
        val ks = KeyStore.getInstance(ANDROID_KEYSTORE).apply { load(null) }
        val entry = ks.getEntry(KEY_ALIAS, null) as? KeyStore.PrivateKeyEntry
            ?: throw IllegalStateException("KEYSTORE_PRIVATE_KEY_MISSING")
        return try {
            val signature = Signature.getInstance("SHA256withECDSA").apply {
                initSign(entry.privateKey)
                update(nonce.toByteArray(Charsets.UTF_8))
            }
            val derBytes = signature.sign()
            mapOf(
                "biometric_key_id" to keyMeta.getValue("biometric_key_id"),
                "public_key_spki_base64" to keyMeta.getValue("public_key_spki_base64"),
                "signature_base64" to Base64.encodeToString(derBytes, Base64.NO_WRAP),
            )
        } catch (e: KeyPermanentlyInvalidatedException) {
            runCatching { ks.deleteEntry(KEY_ALIAS) }
            throw SecurityException("BIOMETRIC_KEY_INVALIDATED_REENROLL_REQUIRED", e)
        } catch (e: UserNotAuthenticatedException) {
            throw SecurityException("BIOMETRIC_USER_AUTH_REQUIRED", e)
        }
    }

    /**
     * Prompts the user via AndroidX [BiometricPrompt] before signing [nonce] with the
     * hardware-backed ECDSA P-256 key, failing closed if no secure screen lock exists.
     */
    fun signChallengeNonceWithPrompt(
        activity: FragmentActivity,
        nonce: String,
        onSuccess: (Map<String, String>) -> Unit,
        onError: (String, String) -> Unit,
    ) {
        val trimmed = nonce.trim()
        if (trimmed.isEmpty()) {
            onError("EMPTY_NONCE", "Challenge nonce cannot be empty")
            return
        }

        val km = activity.getSystemService(Context.KEYGUARD_SERVICE) as? KeyguardManager
        val isDeviceSecure = km?.isDeviceSecure == true
        if (!isDeviceSecure) {
            onError("DEVICE_LOCK_REQUIRED", "يرجى تفعيل قفل الشاشة والبصمة على الجهاز أولاً.")
            return
        }

        val allowedAuthenticators = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            BiometricManager.Authenticators.BIOMETRIC_STRONG or
                BiometricManager.Authenticators.DEVICE_CREDENTIAL
        } else {
            BiometricManager.Authenticators.BIOMETRIC_WEAK or
                BiometricManager.Authenticators.DEVICE_CREDENTIAL
        }
        val biometricManager = BiometricManager.from(activity)
        val canAuth = biometricManager.canAuthenticate(allowedAuthenticators)
        if (canAuth != BiometricManager.BIOMETRIC_SUCCESS) {
            onError(
                "BIOMETRIC_UNAVAILABLE",
                "Biometric or device credential authentication is not available (code=$canAuth)",
            )
            return
        }

        if (!promptInProgress.compareAndSet(false, true)) {
            onError("BIOMETRIC_PROMPT_BUSY", "Biometric verification is already active")
            return
        }

        val finished = AtomicBoolean(false)
        val executor = ContextCompat.getMainExecutor(activity)
        val callback = object : BiometricPrompt.AuthenticationCallback() {
            override fun onAuthenticationSucceeded(result: BiometricPrompt.AuthenticationResult) {
                if (!finished.compareAndSet(false, true)) return
                promptInProgress.set(false)
                try {
                    onSuccess(signChallengeNonce(activity, trimmed))
                } catch (e: SecurityException) {
                    val code = if (e.message == "BIOMETRIC_KEY_INVALIDATED_REENROLL_REQUIRED") {
                        "BIOMETRIC_KEY_INVALIDATED_REENROLL_REQUIRED"
                    } else {
                        "BIOMETRIC_AUTH_REQUIRED"
                    }
                    onError(code, e.message ?: "Biometric authentication failed")
                } catch (e: Exception) {
                    onError("KEYSTORE_ERROR", e.message ?: "Keystore signing failed")
                }
            }

            override fun onAuthenticationError(errorCode: Int, errString: CharSequence) {
                if (!finished.compareAndSet(false, true)) return
                promptInProgress.set(false)
                val code = if (errorCode == BiometricPrompt.ERROR_USER_CANCELED ||
                    errorCode == BiometricPrompt.ERROR_NEGATIVE_BUTTON ||
                    errorCode == BiometricPrompt.ERROR_CANCELED
                ) {
                    "BIOMETRIC_CANCELED"
                } else {
                    "BIOMETRIC_AUTH_ERROR_$errorCode"
                }
                onError(code, errString.toString())
            }
        }

        val promptInfo = BiometricPrompt.PromptInfo.Builder()
            .setTitle("تأكيد الهوية البيومترية")
            .setSubtitle("التحقق الطبي الآمن في تطبيق سَنَد")
            .setAllowedAuthenticators(allowedAuthenticators)
            .build()

        try {
            BiometricPrompt(activity, executor, callback).authenticate(promptInfo)
        } catch (e: Exception) {
            if (finished.compareAndSet(false, true)) {
                promptInProgress.set(false)
                onError("BIOMETRIC_UNAVAILABLE", e.message ?: "Unable to launch biometric prompt")
            }
        }
    }
}
