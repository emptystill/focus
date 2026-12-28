package com.focusapp.focus_app

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.net.VpnService

/** Reactiva la protección al encender el teléfono o tras actualizar la app. */
class BootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val action = intent.action
        if (action != Intent.ACTION_BOOT_COMPLETED && action != Intent.ACTION_MY_PACKAGE_REPLACED) return

        // Los recordatorios se pierden al reiniciar: se vuelven a programar.
        Reminders.scheduleAll(context)
        DisableNotice.refresh(context)
        UpdateCheck.schedule(context)
        FocusMode.refresh(context)
        VpnWatchdog.schedule(context)
        SleepMode.refresh(context)
        Steps.sample(context) // el contador vuelve a 0 al reiniciar: se toma el nuevo punto de partida
        Steps.schedule(context)

        val enabled = context
            .getSharedPreferences(BlockerVpnService.PREFS, Context.MODE_PRIVATE)
            .getBoolean(BlockerVpnService.KEY_ENABLED, false)

        // Si la protección estaba activa (aunque se haya apagado desde Ajustes), se vuelve a encender.
        if (enabled && VpnService.prepare(context) == null) {
            try {
                BlockerVpnService.start(context)
            } catch (_: Exception) {
            }
        }
    }
}
