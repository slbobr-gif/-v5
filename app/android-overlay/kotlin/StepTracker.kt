package ru.putnik.app

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.os.Build
import android.os.Handler
import android.os.HandlerThread
import android.os.SystemClock
import android.provider.Settings
import androidx.core.content.ContextCompat
import org.json.JSONObject
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit

/**
 * Встроенный шагомер телефона (TYPE_STEP_COUNTER). Счётчик живёт в железе с момента включения
 * телефона; мы периодически читаем его и раскладываем прирост по локальным дням.
 */
object StepTracker {
    enum class SampleResult { SAVED, UNAVAILABLE, RETRY }

    private data class Reading(val counter: Float, val timestampNanos: Long)

    /** Одно чтение счётчика. Блокирует поток до [timeoutMs]; вызывать не на главном потоке. */
    private fun readCounterBlocking(sm: SensorManager, sensor: Sensor, timeoutMs: Long = 4000L): Reading? {
        val thread = HandlerThread("putnik-steps").apply { start() }
        val latch = CountDownLatch(1)
        var value: Reading? = null
        val listener = object : SensorEventListener {
            override fun onSensorChanged(event: SensorEvent) {
                if (event.values.isNotEmpty()) value = Reading(event.values[0], event.timestamp)
                latch.countDown()
            }

            override fun onAccuracyChanged(s: Sensor?, accuracy: Int) {}
        }
        try {
            if (!sm.registerListener(listener, sensor, SensorManager.SENSOR_DELAY_NORMAL, Handler(thread.looper))) {
                return null
            }
            if (!latch.await(timeoutMs, TimeUnit.MILLISECONDS)) return null
        } finally {
            sm.unregisterListener(listener)
            thread.quitSafely()
        }
        return value
    }

    /**
     * Чтение и запись — под одной блокировкой: иначе показание, снятое раньше, могло записаться позже
     * более свежего, счётчик «уменьшался», и это принималось за перезагрузку — весь счётчик шёл в зачёт ещё раз.
     */
    fun sample(context: Context): SampleResult = synchronized(StepStore.LOCK) {
        if (Build.VERSION.SDK_INT >= 29 &&
            ContextCompat.checkSelfPermission(context, Manifest.permission.ACTIVITY_RECOGNITION) !=
            PackageManager.PERMISSION_GRANTED
        ) return@synchronized SampleResult.UNAVAILABLE

        val sm = context.getSystemService(Context.SENSOR_SERVICE) as SensorManager
        val sensor = sm.getDefaultSensor(Sensor.TYPE_STEP_COUNTER) ?: return@synchronized SampleResult.UNAVAILABLE
        val reading = readCounterBlocking(sm, sensor) ?: return@synchronized SampleResult.RETRY
        val now = System.currentTimeMillis()
        val elapsed = SystemClock.elapsedRealtimeNanos()
        // The sensor's last step can belong to yesterday even when Android delivers it today.
        val measuredAt = if (reading.timestampNanos in 1..elapsed) {
            now - TimeUnit.NANOSECONDS.toMillis(elapsed - reading.timestampNanos)
        } else now
        val bootCount = Settings.Global.getInt(context.contentResolver, Settings.Global.BOOT_COUNT, -1)
        if (StepStore(context).record(reading.counter, reading.timestampNanos, measuredAt, now, bootCount)) {
            SampleResult.SAVED
        } else SampleResult.RETRY
    }
}

/** Шаги по локальным дням, накопленные с датчика. Хранятся 45 дней. */
class StepStore(context: Context) {
    private val prefs = context.getSharedPreferences("putnik_steps", Context.MODE_PRIVATE)

    // Блокировка общая на процесс: StepWorker и экран читают датчик параллельно, и каждый создаёт
    // свой StepStore — @Synchronized на экземпляре не спасал от двойного зачёта одного прироста.
    fun record(counter: Float, timestamp: Long, measuredAt: Long, now: Long, bootCount: Int): Boolean = synchronized(LOCK) {
        if (!counter.isFinite() || counter < 0f) return@synchronized false
        val last = prefs.getFloat("lastCounter", -1f)
        val previousBoot = prefs.getInt("bootCount", -1)
        val rebooted = previousBoot >= 0 && bootCount >= 0 && previousBoot != bootCount
        val sameBoot = previousBoot >= 0 && previousBoot == bootCount
        val lastTimestamp = prefs.getLong("sensorTimestamp", 0L)
        if (sameBoot && timestamp > 0 && timestamp < lastTimestamp) return@synchronized true
        val days = days().toMutableMap()
        if (last >= 0f) {
            // Credit the new counter after a reboot. Without a boot marker,
            // keep the legacy fallback; a same-boot decrease only resets the baseline.
            var delta = if (rebooted || (!sameBoot && counter < last)) counter.toInt() else (counter - last).toInt()
            if (delta < 0 || delta > 100_000) delta = 0
            if (delta > 0) {
                val sampleDay = dayKey(measuredAt)
                days[sampleDay] = (days[sampleDay] ?: 0) + delta
            }
        }
        val cutoff = dayKey(now - 45L * 24 * 3600 * 1000)
        val kept = days.filterKeys { it >= cutoff }
        prefs.edit()
            .putFloat("lastCounter", counter)
            .putInt("bootCount", bootCount)
            .putLong("sensorTimestamp", timestamp)
            .putString("days", JSONObject(kept as Map<*, *>).toString())
            .commit()
    }

    fun days(): Map<String, Int> {
        val raw = prefs.getString("days", null) ?: return emptyMap()
        return try {
            val o = JSONObject(raw)
            val out = HashMap<String, Int>()
            val keys = o.keys()
            while (keys.hasNext()) {
                val k = keys.next()
                out[k] = o.optInt(k, 0)
            }
            out
        } catch (e: Exception) {
            emptyMap()
        }
    }

    companion object {
        /** Одна на процесс: StepWorker и экран создают свои StepStore. */
        val LOCK = Any()

        fun dayKey(ms: Long): String = SimpleDateFormat("yyyy-MM-dd", Locale.US).format(Date(ms))
    }
}
