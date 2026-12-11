package com.tuinstituto.fitness_tracker

import android.media.AudioManager
import android.media.ToneGenerator
import androidx.biometric.BiometricManager
import androidx.biometric.BiometricPrompt
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlin.coroutines.resume

class MainActivity : FlutterFragmentActivity(), BiometricHostApi {

    companion object {
        private const val ALERT_TONE_CHANNEL =
            "com.tuinstituto.fitness_tracker/alert_tone"
    }

    private var toneGenerator: ToneGenerator? = null
    private var alertToneChannel: MethodChannel? = null

    private val allowedAuthenticators: Int =
        BiometricManager.Authenticators.BIOMETRIC_STRONG or
            BiometricManager.Authenticators.BIOMETRIC_WEAK

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        BiometricHostApi.setUp(flutterEngine.dartExecutor.binaryMessenger, this)

        alertToneChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            ALERT_TONE_CHANNEL
        ).also { channel ->
            channel.setMethodCallHandler { call, result ->
                when (call.method) {
                    "playBeep" -> {
                        val durationMs = call.argument<Int>("durationMs") ?: 220
                        playAlertBeep(durationMs)
                        result.success(true)
                    }
                    "stopBeep" -> {
                        stopAlertBeep()
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            }
        }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        BiometricHostApi.setUp(flutterEngine.dartExecutor.binaryMessenger, null)
        alertToneChannel?.setMethodCallHandler(null)
        alertToneChannel = null
        releaseToneGenerator()
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun onDestroy() {
        releaseToneGenerator()
        super.onDestroy()
    }

    private fun playAlertBeep(durationMs: Int) {
        try {
            val generator = toneGenerator
                ?: ToneGenerator(AudioManager.STREAM_MUSIC, 95).also {
                    toneGenerator = it
                }
            generator.startTone(ToneGenerator.TONE_PROP_BEEP, durationMs)
        } catch (_: Throwable) {
            // Evitar interrumpir la alerta si el audio hardware no está disponible.
        }
    }

    private fun stopAlertBeep() {
        try {
            toneGenerator?.stopTone()
        } catch (_: Throwable) {
            // Ignorar si ya fue liberado.
        }
    }

    private fun releaseToneGenerator() {
        try {
            toneGenerator?.stopTone()
            toneGenerator?.release()
        } catch (_: Throwable) {
            // Ignorar errores al liberar recursos de audio.
        } finally {
            toneGenerator = null
        }
    }

    override fun canAuthenticate(): Boolean {
        val biometricManager = BiometricManager.from(this)
        return biometricManager.canAuthenticate(allowedAuthenticators) ==
            BiometricManager.BIOMETRIC_SUCCESS
    }

    override suspend fun authenticate(): BiometricAuthResult {
        val biometricManager = BiometricManager.from(this)
        val status = biometricManager.canAuthenticate(allowedAuthenticators)

        if (status != BiometricManager.BIOMETRIC_SUCCESS) {
            val unavailableMessage = when (status) {
                BiometricManager.BIOMETRIC_ERROR_NO_HARDWARE ->
                    "Este dispositivo no cuenta con sensor biométrico."
                BiometricManager.BIOMETRIC_ERROR_HW_UNAVAILABLE ->
                    "El sensor biométrico no está disponible en este momento."
                BiometricManager.BIOMETRIC_ERROR_NONE_ENROLLED ->
                    "No hay huellas o datos biométricos registrados en el dispositivo."
                BiometricManager.BIOMETRIC_ERROR_SECURITY_UPDATE_REQUIRED ->
                    "Se requiere una actualización de seguridad para usar biometría."
                else ->
                    "La autenticación biométrica no está disponible en este dispositivo."
            }
            return BiometricAuthResult(success = false, message = unavailableMessage)
        }

        return suspendCancellableCoroutine { continuation ->
            val executor = ContextCompat.getMainExecutor(this)

            val callback = object : BiometricPrompt.AuthenticationCallback() {
                override fun onAuthenticationSucceeded(
                    result: BiometricPrompt.AuthenticationResult
                ) {
                    super.onAuthenticationSucceeded(result)
                    if (continuation.isActive) {
                        continuation.resume(
                            BiometricAuthResult(
                                success = true,
                                message = "Autenticación biométrica exitosa."
                            )
                        )
                    }
                }

                override fun onAuthenticationError(
                    errorCode: Int,
                    errString: CharSequence
                ) {
                    super.onAuthenticationError(errorCode, errString)
                    if (continuation.isActive) {
                        val errorMessage = when (errorCode) {
                            BiometricPrompt.ERROR_USER_CANCELED,
                            BiometricPrompt.ERROR_NEGATIVE_BUTTON,
                            BiometricPrompt.ERROR_CANCELED ->
                                "Autenticación cancelada por el usuario."
                            BiometricPrompt.ERROR_LOCKOUT ->
                                "Demasiados intentos fallidos. Intenta nuevamente más tarde."
                            BiometricPrompt.ERROR_LOCKOUT_PERMANENT ->
                                "Autenticación biométrica bloqueada. Usa el PIN o patrón del dispositivo."
                            else ->
                                errString.toString().ifBlank {
                                    "Error durante la autenticación biométrica."
                                }
                        }
                        continuation.resume(
                            BiometricAuthResult(
                                success = false,
                                message = errorMessage
                            )
                        )
                    }
                }

                override fun onAuthenticationFailed() {
                    super.onAuthenticationFailed()
                    // El diálogo permanece abierto para permitir reintentos.
                }
            }

            val biometricPrompt = BiometricPrompt(this, executor, callback)

            val promptInfo = BiometricPrompt.PromptInfo.Builder()
                .setTitle("Autenticación Biométrica")
                .setSubtitle("Inicia sesión en Fitness Tracker con tu huella")
                .setDescription("Coloca tu dedo en el sensor para verificar tu identidad")
                .setNegativeButtonText("Cancelar")
                .setAllowedAuthenticators(allowedAuthenticators)
                .build()

            continuation.invokeOnCancellation {
                biometricPrompt.cancelAuthentication()
            }

            biometricPrompt.authenticate(promptInfo)
        }
    }
}
