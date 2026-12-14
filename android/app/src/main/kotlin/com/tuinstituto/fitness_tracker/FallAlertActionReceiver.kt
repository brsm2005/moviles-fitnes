package com.tuinstituto.fitness_tracker

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/**
 * Recibe la acción "Sí, estoy bien" directamente desde la notificación de caída
 * para cancelar la alerta sin necesidad de desbloquear o abrir la pantalla.
 */
class FallAlertActionReceiver : BroadcastReceiver() {

    companion object {
        @Volatile
        private var acknowledgeListener: (() -> Unit)? = null

        @Volatile
        var pendingAcknowledge: Boolean = false
            private set

        fun setAcknowledgeListener(listener: (() -> Unit)?) {
            acknowledgeListener = listener
            if (listener != null && pendingAcknowledge) {
                pendingAcknowledge = false
                listener.invoke()
            }
        }

        fun consumePendingAcknowledge(): Boolean {
            val wasPending = pendingAcknowledge
            pendingAcknowledge = false
            return wasPending
        }
    }

    override fun onReceive(context: Context, intent: Intent?) {
        if (intent?.action != FitnessBackgroundService.ACTION_ACKNOWLEDGE_FALL) return

        FitnessBackgroundService.cancelFallAlertNotification(context)
        AlertAudioController.restoreAlertVolume(context)
        val listener = acknowledgeListener
        if (listener != null) {
            listener.invoke()
        } else {
            pendingAcknowledge = true
        }
    }
}
