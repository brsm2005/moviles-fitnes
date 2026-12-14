package com.tuinstituto.fitness_tracker

import android.content.Context
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.media.ToneGenerator
import android.os.Build

/**
 * Controla el volumen y los tonos de alerta en Android para garantizar que
 * todas las alertas (voz TTS, pitidos de caída y notificaciones críticas)
 * suenen siempre al 100% de volumen, incluso en segundo plano o con el
 * volumen multimedia reducido.
 */
object AlertAudioController {
    private val lock = Any()

    private var toneGenerator: ToneGenerator? = null
    private var previousMusicVolume: Int? = null
    private var previousAlarmVolume: Int? = null
    private var focusRequest: AudioFocusRequest? = null

    fun ensureMaxAlertVolume(context: Context): Boolean {
        synchronized(lock) {
            val audioManager =
                context.getSystemService(Context.AUDIO_SERVICE) as? AudioManager
                    ?: return false

            requestAlertAudioFocus(audioManager)

            val maxMusic = audioManager.getStreamMaxVolume(AudioManager.STREAM_MUSIC)
            val currentMusic = audioManager.getStreamVolume(AudioManager.STREAM_MUSIC)
            if (previousMusicVolume == null) {
                previousMusicVolume = currentMusic
            }
            if (currentMusic < maxMusic) {
                try {
                    audioManager.setStreamVolume(AudioManager.STREAM_MUSIC, maxMusic, 0)
                } catch (_: SecurityException) {
                    // Algunos dispositivos en modo No Molestar estricto restringen cambios.
                } catch (_: Throwable) {
                    // Continuar intentando elevar STREAM_ALARM.
                }
            }

            val maxAlarm = audioManager.getStreamMaxVolume(AudioManager.STREAM_ALARM)
            val currentAlarm = audioManager.getStreamVolume(AudioManager.STREAM_ALARM)
            if (previousAlarmVolume == null) {
                previousAlarmVolume = currentAlarm
            }
            if (currentAlarm < maxAlarm) {
                try {
                    audioManager.setStreamVolume(AudioManager.STREAM_ALARM, maxAlarm, 0)
                } catch (_: SecurityException) {
                    // Ignorar si la política del dispositivo bloquea el ajuste.
                } catch (_: Throwable) {
                    // No interrumpir la alerta.
                }
            }

            return true
        }
    }

    fun playBeep(context: Context, durationMs: Int): Boolean {
        synchronized(lock) {
            ensureMaxAlertVolume(context)
            return try {
                val generator = toneGenerator
                    ?: ToneGenerator(
                        AudioManager.STREAM_ALARM,
                        ToneGenerator.MAX_VOLUME
                    ).also {
                        toneGenerator = it
                    }
                generator.startTone(ToneGenerator.TONE_PROP_BEEP, durationMs)
                true
            } catch (_: Throwable) {
                // Respaldo en STREAM_MUSIC al 100% si STREAM_ALARM falla en algún hardware.
                try {
                    releaseToneGeneratorLocked()
                    val fallback = ToneGenerator(
                        AudioManager.STREAM_MUSIC,
                        ToneGenerator.MAX_VOLUME
                    ).also {
                        toneGenerator = it
                    }
                    fallback.startTone(ToneGenerator.TONE_PROP_BEEP, durationMs)
                    true
                } catch (_: Throwable) {
                    false
                }
            }
        }
    }

    fun stopBeep() {
        synchronized(lock) {
            try {
                toneGenerator?.stopTone()
            } catch (_: Throwable) {
                // Ignorar si ya fue liberado.
            }
        }
    }

    fun restoreAlertVolume(context: Context) {
        synchronized(lock) {
            try {
                toneGenerator?.stopTone()
            } catch (_: Throwable) {
                // Ignorar.
            }

            val audioManager =
                context.getSystemService(Context.AUDIO_SERVICE) as? AudioManager
            if (audioManager != null) {
                previousMusicVolume?.let { savedMusic ->
                    try {
                        audioManager.setStreamVolume(
                            AudioManager.STREAM_MUSIC,
                            savedMusic,
                            0
                        )
                    } catch (_: Throwable) {
                        // Ignorar restricciones del sistema.
                    }
                }
                previousAlarmVolume?.let { savedAlarm ->
                    try {
                        audioManager.setStreamVolume(
                            AudioManager.STREAM_ALARM,
                            savedAlarm,
                            0
                        )
                    } catch (_: Throwable) {
                        // Ignorar restricciones del sistema.
                    }
                }
                abandonAlertAudioFocus(audioManager)
            }

            previousMusicVolume = null
            previousAlarmVolume = null
        }
    }

    fun release() {
        synchronized(lock) {
            releaseToneGeneratorLocked()
        }
    }

    private fun releaseToneGeneratorLocked() {
        try {
            toneGenerator?.stopTone()
            toneGenerator?.release()
        } catch (_: Throwable) {
            // Ignorar errores al liberar hardware de audio.
        } finally {
            toneGenerator = null
        }
    }

    private fun requestAlertAudioFocus(audioManager: AudioManager) {
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                if (focusRequest == null) {
                    val attributes = AudioAttributes.Builder()
                        .setUsage(AudioAttributes.USAGE_ALARM)
                        .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                        .build()
                    focusRequest = AudioFocusRequest.Builder(
                        AudioManager.AUDIOFOCUS_GAIN_TRANSIENT_MAY_DUCK
                    )
                        .setAudioAttributes(attributes)
                        .setWillPauseWhenDucked(false)
                        .build()
                }
                focusRequest?.let { audioManager.requestAudioFocus(it) }
            } else {
                @Suppress("DEPRECATION")
                audioManager.requestAudioFocus(
                    null,
                    AudioManager.STREAM_ALARM,
                    AudioManager.AUDIOFOCUS_GAIN_TRANSIENT_MAY_DUCK
                )
            }
        } catch (_: Throwable) {
            // No bloquear la alerta si el foco de audio falla.
        }
    }

    private fun abandonAlertAudioFocus(audioManager: AudioManager) {
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                focusRequest?.let { audioManager.abandonAudioFocusRequest(it) }
                focusRequest = null
            } else {
                @Suppress("DEPRECATION")
                audioManager.abandonAudioFocus(null)
            }
        } catch (_: Throwable) {
            // Ignorar.
        }
    }
}
