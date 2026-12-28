package com.focusapp.focus_app

import android.Manifest
import android.app.AlarmManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import org.json.JSONObject
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Date
import java.util.Locale

/**
 * Pasos con el contador del teléfono (TYPE_STEP_COUNTER: lo cuenta un chip de
 * bajo consumo aunque la pantalla esté apagada). El sensor da el total desde
 * que se encendió el teléfono; aquí se lee cada ~15 min y se suma la
 * diferencia al día en curso.
 */
object Steps {
    private const val PREFS = "steps"
    private const val KEY_LAST = "last"
    private const val KEY_DAYS = "days"
    private const val KEEP_DAYS = 120

    /** Más que esto entre dos lecturas es un error del sensor. */
    private const val MAX_DELTA = 60_000f

    private fun prefs(c: Context) = c.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    private fun sensors(c: Context) = c.getSystemService(Context.SENSOR_SERVICE) as SensorManager

    fun available(c: Context) = sensors(c).getDefaultSensor(Sensor.TYPE_STEP_COUNTER) != null

    fun permitted(c: Context) = Build.VERSION.SDK_INT < 29 ||
        c.checkSelfPermission(Manifest.permission.ACTIVITY_RECOGNITION) == PackageManager.PERMISSION_GRANTED

    private fun dayKey(ts: Long) = SimpleDateFormat("yyyy-MM-dd", Locale.US).format(Date(ts))

    @Volatile private var lastSampleAt = 0L

    /** Lee el contador y llama a [done] (en el hilo principal) al terminar. */
    fun sample(c: Context, done: (() -> Unit)? = null) {
        val app = c.applicationContext
        if (!available(app) || !permitted(app)) {
            done?.invoke()
            return
        }
        val sm = sensors(app)
        val sensor = sm.getDefaultSensor(Sensor.TYPE_STEP_COUNTER)
        val handler = Handler(Looper.getMainLooper())
        var finished = false
        lateinit var listener: SensorEventListener
        val finish = {
            if (!finished) {
                finished = true
                sm.unregisterListener(listener)
                done?.invoke()
            }
        }
        listener = object : SensorEventListener {
            override fun onSensorChanged(e: SensorEvent) {
                record(app, e.values[0])
                finish()
            }

            override fun onAccuracyChanged(s: Sensor?, a: Int) {}
        }
        sm.registerListener(listener, sensor, SensorManager.SENSOR_DELAY_NORMAL, 0)
        handler.postDelayed({ finish() }, 4000) // algunos teléfonos no responden si no hubo pasos
        lastSampleAt = SystemClock.elapsedRealtime()
    }

    /** Desde el escudo de accesibilidad: como mucho cada 5 min. */
    fun sampleThrottled(c: Context) {
        if (SystemClock.elapsedRealtime() - lastSampleAt < 5 * 60_000L) return
        sample(c)
    }

    @Synchronized
    private fun record(c: Context, value: Float) {
        val p = prefs(c)
        val last = p.getFloat(KEY_LAST, -1f)
        val delta = when {
            last < 0f -> 0f // primera lectura: solo es el punto de partida
            value >= last -> value - last
            else -> value // se reinició el teléfono: el contador volvió a 0
        }
        val days = try {
            JSONObject(p.getString(KEY_DAYS, "{}") ?: "{}")
        } catch (_: Exception) {
            JSONObject()
        }
        if (delta in 0f..MAX_DELTA) {
            val key = dayKey(System.currentTimeMillis())
            days.put(key, days.optInt(key, 0) + delta.toInt())
        }
        // Se guardan los últimos días.
        val keys = days.keys().asSequence().toList().sorted()
        if (keys.size > KEEP_DAYS) keys.take(keys.size - KEEP_DAYS).forEach { days.remove(it) }
        p.edit().putFloat(KEY_LAST, value).putString(KEY_DAYS, days.toString()).apply()
    }

    fun days(c: Context): String = prefs(c).getString(KEY_DAYS, "{}") ?: "{}"

    /** Restaurar una copia: por cada día se queda la cifra mayor (nunca se pierden pasos). */
    @Synchronized
    fun importDays(c: Context, json: String) {
        val incoming = try {
            JSONObject(json)
        } catch (_: Exception) {
            return
        }
        val days = try {
            JSONObject(days(c))
        } catch (_: Exception) {
            JSONObject()
        }
        for (k in incoming.keys()) {
            val v = incoming.optInt(k, 0)
            if (v > days.optInt(k, 0)) days.put(k, v)
        }
        prefs(c).edit().putString(KEY_DAYS, days.toString()).apply()
    }

    // ---------------- Lecturas periódicas ----------------

    private fun pi(c: Context, code: Int) = PendingIntent.getBroadcast(
        c, code, Intent(c, StepsReceiver::class.java),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
    )

    /** Cada ~15 min (sin despertar al teléfono a propósito) y justo antes de medianoche. */
    fun schedule(c: Context) {
        if (!available(c) || !permitted(c)) return
        val am = c.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        am.setInexactRepeating(
            AlarmManager.RTC, System.currentTimeMillis() + AlarmManager.INTERVAL_FIFTEEN_MINUTES,
            AlarmManager.INTERVAL_FIFTEEN_MINUTES, pi(c, 7500),
        )
        val midnight = Calendar.getInstance().apply {
            set(Calendar.HOUR_OF_DAY, 23)
            set(Calendar.MINUTE, 59)
            set(Calendar.SECOND, 30)
            set(Calendar.MILLISECOND, 0)
            if (timeInMillis <= System.currentTimeMillis()) add(Calendar.DAY_OF_YEAR, 1)
        }.timeInMillis
        val p = pi(c, 7501)
        if (Build.VERSION.SDK_INT < 31 || am.canScheduleExactAlarms()) {
            am.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, midnight, p)
        } else {
            am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, midnight, p)
        }
    }

    // ---------------- Prueba en vivo ----------------

    private var live: SensorEventListener? = null
    @Volatile private var liveSteps = 0
    @Volatile private var liveStart = -1f
    @Volatile private var liveCounter = 0
    @Volatile private var usesDetector = false

    /** Cuenta los pasos desde ahora (detector de pasos, o el contador si no hay detector). */
    fun startLive(c: Context): Boolean {
        stopLive(c)
        if (!permitted(c)) return false
        val sm = sensors(c)
        val detector = sm.getDefaultSensor(Sensor.TYPE_STEP_DETECTOR)
        val counter = sm.getDefaultSensor(Sensor.TYPE_STEP_COUNTER) ?: return false
        liveSteps = 0
        liveStart = -1f
        liveCounter = 0
        usesDetector = false
        val l = object : SensorEventListener {
            override fun onSensorChanged(e: SensorEvent) {
                when (e.sensor.type) {
                    Sensor.TYPE_STEP_DETECTOR -> {
                        usesDetector = true
                        liveSteps++
                    }
                    Sensor.TYPE_STEP_COUNTER -> {
                        if (liveStart < 0f) liveStart = e.values[0]
                        liveCounter = (e.values[0] - liveStart).toInt()
                    }
                }
            }

            override fun onAccuracyChanged(s: Sensor?, a: Int) {}
        }
        if (detector != null) sm.registerListener(l, detector, SensorManager.SENSOR_DELAY_FASTEST, 0)
        sm.registerListener(l, counter, SensorManager.SENSOR_DELAY_FASTEST, 0)
        live = l
        return true
    }

    /** El contador es el dato oficial; el detector solo adelanta la cifra mientras se camina. */
    fun liveCount(): Int = if (usesDetector) maxOf(liveSteps, liveCounter) else liveCounter

    fun stopLive(c: Context) {
        live?.let { sensors(c).unregisterListener(it) }
        live = null
    }
}

class StepsReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val pending = goAsync()
        Steps.sample(context) {
            Steps.schedule(context)
            pending.finish()
        }
    }
}
