package ru.putnik.app

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.hardware.Sensor
import android.hardware.SensorManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import androidx.health.connect.client.PermissionController
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import android.util.Log
import kotlinx.coroutines.CoroutineExceptionHandler
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

/**
 * Хост Flutter. FlutterFragmentActivity (а не FlutterActivity) нужен,
 * чтобы зарегистрировать системный диалог разрешений Health Connect.
 */
class MainActivity : FlutterFragmentActivity() {

    // Исключение в корутине не должно ронять приложение — только логируется
    private val scope = CoroutineScope(
        SupervisorJob() + Dispatchers.Main +
            CoroutineExceptionHandler { _, e -> Log.e("Putnik", "coroutine failed", e) }
    )
    private var pendingActivity: MethodChannel.Result? = null
    private var pendingNotify: MethodChannel.Result? = null
    private var pendingHealth: MethodChannel.Result? = null

    /** id уведомления, по которому открыли приложение (для аналитики), до чтения из Dart. */
    private var openedNotification: Int? = null

    private fun captureNotification(i: Intent?) {
        val id = i?.getIntExtra(Notifications.EXTRA_ID, -1) ?: -1
        if (id >= 0) {
            openedNotification = id
            i?.removeExtra(Notifications.EXTRA_ID)
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        captureNotification(intent)
        // Повторный вход в работающее приложение: кадр уже есть, «запуск оборвался» не ставим
        if (CrashLog.drawn) CrashLog.markStarted(applicationContext)
    }

    override fun onResume() {
        super.onResume()
        if (CrashLog.drawn) CrashLog.markStarted(applicationContext)
    }

    private val healthLauncher = registerForActivityResult(
        PermissionController.createRequestPermissionResultContract()
    ) { granted ->
        val ok = granted.containsAll(HealthReader.PERMISSIONS)
        // Считаем отказы: после двух Health Connect молча перестаёт показывать диалог
        val denials = if (ok) 0 else permPrefs.getInt(KEY_HC_DENIALS, 0) + 1
        permPrefs.edit().putInt(KEY_HC_DENIALS, denials).apply()
        pendingHealth?.success(ok)
        pendingHealth = null
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger

        MethodChannel(messenger, "putnik/steps").setMethodCallHandler { call, result ->
            when (call.method) {
                "getStatus" -> scope.launch {
                    val status = try {
                        stepsStatus()
                    } catch (e: Exception) {
                        Log.e("Putnik", "status failed", e)
                        mapOf("sensorAvailable" to false, "activityPermission" to hasActivityPermission(),
                            "hcStatus" to "unavailable", "hcPermission" to false)
                    }
                    result.success(status)
                }
                "requestActivityPermission" -> requestActivityPermission(result)
                "requestHealthPermission" -> requestHealthPermission(result)
                // Имя установленного приложения часов (null — нет ни одного известного)
                "watchAppName" -> result.success(HealthReader.watchApp(this)?.first)
                // Открыть приложение часов: при открытии оно синхронизирует часы и пишет шаги в Health Connect
                "openWatchApp" -> {
                    val app = HealthReader.watchApp(this)
                    val ok = app != null && try {
                        startActivity(app.second.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)); true
                    } catch (e: Exception) { false }
                    result.success(ok)
                }
                "openHealthConnectInstall" -> {
                    openHealthConnectInstall()
                    result.success(true)
                }
                "startBackgroundTracking" -> {
                    StepWorker.schedule(applicationContext)
                    result.success(true)
                }
                "openHealthConnectSettings" -> {
                    result.success(openHealthConnectSettings())
                }
                "getDailySteps" -> {
                    val days = call.argument<Int>("days") ?: 30
                    val hcDays = call.argument<Int>("hcDays") ?: days
                    scope.launch {
                        val data = try {
                            dailySteps(hcDays)
                        } catch (e: Exception) {
                            Log.e("Putnik", "daily steps failed", e)
                            mapOf("days" to emptyMap<String, Long>(), "sensor" to emptyMap<String, Long>(),
                                "hc" to emptyMap<String, Long>(), "hcState" to "failed")
                        }
                        result.success(data)
                    }
                }
                else -> result.notImplemented()
            }
        }

        captureNotification(intent)
        MethodChannel(messenger, "putnik/notify").setMethodCallHandler { call, result ->
            when (call.method) {
                "appStarted" -> {
                    CrashLog.markStarted(applicationContext)
                    Log.i("Putnik", "Application UI ready")
                    result.success(true)
                }
                "consumeOpened" -> {
                    result.success(openedNotification)
                    openedNotification = null
                }
                // Внешняя ссылка (RuStore: подписки, история платежей; справка в браузере). false — нечем открыть.
                "openUri" -> {
                    val uri = call.argument<String>("uri") ?: ""
                    val ok = try {
                        startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(uri)).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                        true
                    } catch (e: Exception) {
                        false
                    }
                    result.success(ok)
                }
                "hasPermission" -> result.success(Notifications.hasPermission(this))
                "requestPermission" -> requestNotifyPermission(result)
                "replaceAll" -> {
                    @Suppress("UNCHECKED_CAST")
                    val items = (call.argument<List<Any?>>("items") ?: emptyList())
                        .mapNotNull { it as? Map<String, Any?> }
                    Notifications.replaceAll(applicationContext, items)
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }
    }

    // ---------------------------------------------------------------- шаги

    private fun hasActivityPermission(): Boolean =
        Build.VERSION.SDK_INT < 29 ||
            ContextCompat.checkSelfPermission(this, Manifest.permission.ACTIVITY_RECOGNITION) ==
            PackageManager.PERMISSION_GRANTED

    private suspend fun stepsStatus(): Map<String, Any> {
        val sm = getSystemService(SENSOR_SERVICE) as SensorManager
        val hcStatus = HealthReader.statusString(this)
        val hcGranted = if (hcStatus == "available") HealthReader.granted(this) else false
        // Выдали в настройках Health Connect — счётчик отказов больше не нужен (после отзыва снова покажем диалог)
        if (hcGranted && permPrefs.getInt(KEY_HC_DENIALS, 0) != 0) permPrefs.edit().putInt(KEY_HC_DENIALS, 0).apply()
        return mapOf(
            "sensorAvailable" to (sm.getDefaultSensor(Sensor.TYPE_STEP_COUNTER) != null),
            "activityPermission" to hasActivityPermission(),
            "hcStatus" to hcStatus,
            "hcPermission" to hcGranted,
        )
    }

    /**
     * Шаги по дням: датчик телефона (вся история StepStore) и Health Connect за [hcDays] суток.
     * Итог дня — максимум, никогда не сумма: часы и телефон считают одни и те же шаги.
     */
    private suspend fun dailySteps(hcDays: Int): Map<String, Any> {
        withContext(Dispatchers.IO) {
            try {
                StepTracker.sample(applicationContext)
            } catch (e: Exception) {
            }
        }
        val sensor: Map<String, Long> = StepStore(applicationContext).days().mapValues { it.value.toLong() }
        var hc: Map<String, Long> = emptyMap()
        var origins: List<String> = emptyList()
        var sources: Map<String, Long> = emptyMap()
        // ok | no_permission | unavailable | failed — для экрана диагностики
        var hcState = "unavailable"
        if (HealthReader.statusString(this) == "available") {
            if (!HealthReader.granted(this)) {
                hcState = "no_permission"
            } else {
                try {
                    val r = HealthReader.dailySteps(this, hcDays)
                    hc = r.days
                    origins = r.originsToday.ifEmpty { r.originsAll }
                    sources = r.sourcesToday
                    hcState = "ok"
                } catch (e: Exception) {
                    // Например, превышен лимит запросов Health Connect: шаги не теряются, дочитаем в следующий раз
                    Log.e("Putnik", "health connect read failed", e)
                    hcState = "failed"
                }
            }
        }
        val merged = HashMap<String, Long>()
        for ((d, v) in sensor) merged[d] = maxOf(merged[d] ?: 0L, v)
        for ((d, v) in hc) merged[d] = maxOf(merged[d] ?: 0L, v)
        return mapOf(
            "days" to merged,
            "sensor" to sensor,
            "hc" to hc,
            "hcState" to hcState,
            "hcDays" to hcDays,
            "hcOrigins" to origins,
            "hcSources" to sources,
        )
    }

    private fun requestActivityPermission(result: MethodChannel.Result) {
        if (hasActivityPermission()) {
            StepWorker.schedule(applicationContext)
            result.success(true)
            return
        }
        if (deniedForever(Manifest.permission.ACTIVITY_RECOGNITION)) {
            openAppSettings()
            result.success(false)
            return
        }
        markAsked(Manifest.permission.ACTIVITY_RECOGNITION)
        pendingActivity = result
        ActivityCompat.requestPermissions(this, arrayOf(Manifest.permission.ACTIVITY_RECOGNITION), REQ_ACTIVITY)
    }

    private fun requestHealthPermission(result: MethodChannel.Result) {
        if (HealthReader.statusString(this) != "available") {
            result.success(false)
            return
        }
        if (permPrefs.getInt(KEY_HC_DENIALS, 0) >= 2) {
            // Диалог больше не появится — ведём на экран разрешений Health Connect.
            // Вернувшись, приложение перечитает статус (onResume → refreshPermissions).
            openHealthConnectSettings()
            result.success(false)
            return
        }
        pendingHealth = result
        try {
            healthLauncher.launch(HealthReader.PERMISSIONS)
        } catch (e: Exception) {
            pendingHealth = null
            result.success(false)
        }
    }

    private fun openHealthConnectInstall() {
        startFirst(HealthReader.installIntents())
    }

    private fun openHealthConnectSettings(): Boolean = startFirst(HealthReader.settingsIntents(this))

    /** Открыть первый из вариантов, который есть на телефоне. */
    private fun startFirst(intents: List<Intent>): Boolean {
        for (i in intents) {
            try {
                startActivity(i)
                return true
            } catch (e: Exception) {
            }
        }
        return false
    }

    // ---------------------------------------------------------------- уведомления

    private fun requestNotifyPermission(result: MethodChannel.Result) {
        if (Notifications.hasPermission(this)) {
            result.success(true)
            return
        }
        if (deniedForever(Manifest.permission.POST_NOTIFICATIONS)) {
            openAppSettings()
            result.success(false)
            return
        }
        markAsked(Manifest.permission.POST_NOTIFICATIONS)
        pendingNotify = result
        ActivityCompat.requestPermissions(this, arrayOf(Manifest.permission.POST_NOTIFICATIONS), REQ_NOTIFY)
    }

    // ---------------------------------------------------------------- отказ «навсегда»

    private val permPrefs by lazy { getSharedPreferences("putnik_perm", MODE_PRIVATE) }

    private fun markAsked(permission: String) = permPrefs.edit().putBoolean(permission, true).apply()

    /**
     * После второго отказа Android больше не показывает системный диалог — кнопка «Разрешить»
     * молча ничего бы не делала. В этом случае ведём игрока в настройки приложения.
     */
    private fun deniedForever(permission: String): Boolean =
        permPrefs.getBoolean(permission, false) &&
            !ActivityCompat.shouldShowRequestPermissionRationale(this, permission)

    private fun openAppSettings() {
        try {
            startActivity(
                Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", packageName, null))
            )
        } catch (e: Exception) {
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        val ok = grantResults.isNotEmpty() && grantResults[0] == PackageManager.PERMISSION_GRANTED
        when (requestCode) {
            REQ_ACTIVITY -> {
                if (ok) {
                    StepWorker.schedule(applicationContext)
                    scope.launch(Dispatchers.IO) {
                        try {
                            StepTracker.sample(applicationContext)
                        } catch (e: Exception) {
                        }
                    }
                }
                pendingActivity?.success(ok)
                pendingActivity = null
            }
            REQ_NOTIFY -> {
                pendingNotify?.success(ok)
                pendingNotify = null
            }
        }
    }

    override fun onDestroy() {
        scope.cancel()
        super.onDestroy()
    }

    companion object {
        private const val REQ_ACTIVITY = 501
        private const val REQ_NOTIFY = 502
        private const val KEY_HC_DENIALS = "hc_denials"
    }
}
