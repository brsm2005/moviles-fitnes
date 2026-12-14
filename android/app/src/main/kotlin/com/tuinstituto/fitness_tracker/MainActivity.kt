package com.tuinstituto.fitness_tracker

import android.Manifest
import android.app.Activity
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.ContactsContract
import android.telephony.SmsManager
import androidx.activity.result.ActivityResultLauncher
import androidx.activity.result.contract.ActivityResultContracts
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
        private const val EMERGENCY_CONTACT_CHANNEL =
            "com.tuinstituto.fitness_tracker/emergency_contact"
        private const val BACKGROUND_MONITORING_CHANNEL =
            "com.tuinstituto.fitness_tracker/background_monitoring"
    }

    private var alertToneChannel: MethodChannel? = null
    private var emergencyContactChannel: MethodChannel? = null
    private var backgroundMonitoringChannel: MethodChannel? = null
    private var pendingContactResult: MethodChannel.Result? = null
    private lateinit var contactPickerLauncher: ActivityResultLauncher<Intent>

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        contactPickerLauncher = registerForActivityResult(
            ActivityResultContracts.StartActivityForResult()
        ) { activityResult ->
            val callback = pendingContactResult
            pendingContactResult = null
            if (callback == null) return@registerForActivityResult

            if (activityResult.resultCode != Activity.RESULT_OK) {
                callback.success(null)
                return@registerForActivityResult
            }

            val contactUri = activityResult.data?.data
            if (contactUri == null) {
                callback.success(null)
                return@registerForActivityResult
            }

            try {
                val projection = arrayOf(
                    ContactsContract.CommonDataKinds.Phone.DISPLAY_NAME,
                    ContactsContract.CommonDataKinds.Phone.NUMBER
                )
                contentResolver.query(contactUri, projection, null, null, null)?.use { cursor ->
                    if (cursor.moveToFirst()) {
                        val nameIdx = cursor.getColumnIndex(
                            ContactsContract.CommonDataKinds.Phone.DISPLAY_NAME
                        )
                        val numberIdx = cursor.getColumnIndex(
                            ContactsContract.CommonDataKinds.Phone.NUMBER
                        )
                        val name = if (nameIdx >= 0) cursor.getString(nameIdx).orEmpty() else ""
                        val phone = if (numberIdx >= 0) cursor.getString(numberIdx).orEmpty() else ""
                        callback.success(
                            mapOf(
                                "name" to name.trim(),
                                "phone" to phone.trim()
                            )
                        )
                        return@registerForActivityResult
                    }
                }
                callback.success(null)
            } catch (error: Throwable) {
                callback.error("CONTACT_PICK_ERROR", error.message, null)
            }
        }
    }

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
                        result.success(AlertAudioController.playBeep(this, durationMs))
                    }
                    "stopBeep" -> {
                        AlertAudioController.stopBeep()
                        result.success(true)
                    }
                    "ensureMaxVolume" -> {
                        result.success(AlertAudioController.ensureMaxAlertVolume(this))
                    }
                    "restoreVolume" -> {
                        AlertAudioController.restoreAlertVolume(this)
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            }
        }

        emergencyContactChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            EMERGENCY_CONTACT_CHANNEL
        ).also { channel ->
            channel.setMethodCallHandler { call, result ->
                when (call.method) {
                    "pickContact" -> {
                        if (pendingContactResult != null) {
                            result.error(
                                "ALREADY_ACTIVE",
                                "Ya hay un selector de contactos abierto.",
                                null
                            )
                            return@setMethodCallHandler
                        }
                        try {
                            pendingContactResult = result
                            val pickIntent = Intent(
                                Intent.ACTION_PICK,
                                ContactsContract.CommonDataKinds.Phone.CONTENT_URI
                            )
                            contactPickerLauncher.launch(pickIntent)
                        } catch (error: Throwable) {
                            pendingContactResult = null
                            result.error("CONTACT_PICK_UNAVAILABLE", error.message, null)
                        }
                    }
                    "sendSms" -> {
                        val phone = call.argument<String>("phone")?.trim().orEmpty()
                        val message = call.argument<String>("message")?.trim().orEmpty()
                        sendEmergencySms(phone, message, result)
                    }
                    "openDialer" -> {
                        val number = call.argument<String>("number")?.trim().orEmpty()
                        openPhoneDialer(number, result)
                    }
                    else -> result.notImplemented()
                }
            }
        }

        backgroundMonitoringChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            BACKGROUND_MONITORING_CHANNEL
        ).also { channel ->
            channel.setMethodCallHandler { call, result ->
                when (call.method) {
                    "startService", "updateService" -> {
                        val title = call.argument<String>("title")?.trim().orEmpty()
                        val body = call.argument<String>("body")?.trim().orEmpty()
                        val includeLocation =
                            call.argument<Boolean>("includeLocation") ?: false
                        val action = if (call.method == "startService") {
                            FitnessBackgroundService.ACTION_START
                        } else {
                            FitnessBackgroundService.ACTION_UPDATE
                        }
                        result.success(
                            dispatchBackgroundService(
                                action = action,
                                title = title,
                                body = body,
                                includeLocation = includeLocation
                            )
                        )
                    }
                    "stopService" -> {
                        result.success(stopBackgroundService())
                    }
                    "isServiceRunning" -> {
                        result.success(FitnessBackgroundService.isRunning)
                    }
                    "showActivityAlertNotification" -> {
                        val title = call.argument<String>("title")?.trim().orEmpty()
                        val body = call.argument<String>("body")?.trim().orEmpty()
                        result.success(
                            FitnessBackgroundService.showActivityAlertNotification(
                                context = this,
                                title = title.ifBlank { "Cambio de actividad" },
                                body = body
                            )
                        )
                    }
                    "showFallAlertNotification" -> {
                        val title = call.argument<String>("title")?.trim().orEmpty()
                        val body = call.argument<String>("body")?.trim().orEmpty()
                        val urgent = call.argument<Boolean>("urgent") ?: false
                        result.success(
                            FitnessBackgroundService.showFallAlertNotification(
                                context = this,
                                title = title.ifBlank { "Posible caída detectada" },
                                body = body,
                                urgent = urgent
                            )
                        )
                    }
                    "cancelFallAlertNotification" -> {
                        FitnessBackgroundService.cancelFallAlertNotification(this)
                        result.success(true)
                    }
                    "consumePendingFallAcknowledge" -> {
                        result.success(FallAlertActionReceiver.consumePendingAcknowledge())
                    }
                    else -> result.notImplemented()
                }
            }
        }

        FallAlertActionReceiver.setAcknowledgeListener {
            runOnUiThread {
                backgroundMonitoringChannel?.invokeMethod(
                    "onFallAcknowledgedFromNotification",
                    null
                )
            }
        }
    }

    private fun dispatchBackgroundService(
        action: String,
        title: String,
        body: String,
        includeLocation: Boolean
    ): Boolean {
        return try {
            FitnessBackgroundService.ensureNotificationChannels(this)
            val serviceIntent = Intent(this, FitnessBackgroundService::class.java).apply {
                this.action = action
                putExtra(FitnessBackgroundService.EXTRA_TITLE, title)
                putExtra(FitnessBackgroundService.EXTRA_BODY, body)
                putExtra(FitnessBackgroundService.EXTRA_INCLUDE_LOCATION, includeLocation)
            }
            ContextCompat.startForegroundService(this, serviceIntent)
            true
        } catch (_: Throwable) {
            false
        }
    }

    private fun stopBackgroundService(): Boolean {
        return try {
            val stopIntent = Intent(this, FitnessBackgroundService::class.java).apply {
                action = FitnessBackgroundService.ACTION_STOP
            }
            if (FitnessBackgroundService.isRunning) {
                startService(stopIntent)
            } else {
                stopService(stopIntent)
            }
            true
        } catch (_: Throwable) {
            false
        }
    }

    private fun sendEmergencySms(
        phone: String,
        message: String,
        result: MethodChannel.Result
    ) {
        if (phone.isBlank() || message.isBlank()) {
            result.error("INVALID_ARGS", "Teléfono o mensaje vacío.", null)
            return
        }

        val hasPermission = ContextCompat.checkSelfPermission(
            this,
            Manifest.permission.SEND_SMS
        ) == PackageManager.PERMISSION_GRANTED

        if (!hasPermission) {
            result.error(
                "SMS_PERMISSION_DENIED",
                "No se ha concedido el permiso para enviar SMS.",
                null
            )
            return
        }

        try {
            val smsManager: SmsManager? = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                getSystemService(SmsManager::class.java)
            } else {
                @Suppress("DEPRECATION")
                SmsManager.getDefault()
            }

            if (smsManager == null) {
                result.error(
                    "SMS_UNAVAILABLE",
                    "El dispositivo no dispone de servicio SMS.",
                    null
                )
                return
            }

            // divideMessage + sendMultipartTextMessage asegura el envío completo
            // incluso con tildes/eñes (codificación UCS-2 de 70 caracteres por segmento).
            val parts = smsManager.divideMessage(message)
            smsManager.sendMultipartTextMessage(phone, null, parts, null, null)
            result.success(true)
        } catch (error: Throwable) {
            result.error(
                "SMS_SEND_FAILED",
                error.message ?: "Error al enviar el SMS de emergencia.",
                null
            )
        }
    }

    private fun openPhoneDialer(number: String, result: MethodChannel.Result) {
        val targetNumber = number.ifBlank { "911" }
        try {
            val dialIntent = Intent(Intent.ACTION_DIAL).apply {
                data = Uri.parse("tel:$targetNumber")
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            startActivity(dialIntent)
            result.success(true)
        } catch (error: Throwable) {
            result.error(
                "DIALER_OPEN_FAILED",
                error.message ?: "No se pudo abrir la app de teléfono.",
                null
            )
        }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        BiometricHostApi.setUp(flutterEngine.dartExecutor.binaryMessenger, null)
        alertToneChannel?.setMethodCallHandler(null)
        alertToneChannel = null
        emergencyContactChannel?.setMethodCallHandler(null)
        emergencyContactChannel = null
        backgroundMonitoringChannel?.setMethodCallHandler(null)
        backgroundMonitoringChannel = null
        FallAlertActionReceiver.setAcknowledgeListener(null)
        pendingContactResult = null
        AlertAudioController.release()
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun onDestroy() {
        AlertAudioController.release()
        super.onDestroy()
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
