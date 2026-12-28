package com.focusapp.focus_app

import android.Manifest
import android.app.Activity
import android.app.KeyguardManager
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.hardware.biometrics.BiometricManager
import android.hardware.biometrics.BiometricPrompt
import android.media.RingtoneManager
import android.net.Uri
import android.net.VpnService
import android.content.ComponentName
import android.os.Build
import android.os.Bundle
import android.os.CancellationSignal
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {

    companion object {
        const val EXTRA_ACTION = "focus_action"
        const val ACTION_SOS = "sos"
        const val ACTION_BLOCKED_PREFIX = "blocked:"
    }

    private val channelName = "focus_app/blocker"
    private val vpnRequestCode = 4242
    private var pendingStart: MethodChannel.Result? = null
    private val backupSaveCode = 4243
    private val backupOpenCode = 4244
    private var pendingBackup: MethodChannel.Result? = null
    private var pendingBackupContent: String? = null
    private val alarmSoundCode = 4245
    private var pendingAlarmSound: MethodChannel.Result? = null
    private var channel: MethodChannel? = null
    private val imageSaveCode = 4246
    private val stepsPermissionCode = 79
    private var pendingStepsPermission: MethodChannel.Result? = null
    private var pendingImage: MethodChannel.Result? = null
    private var pendingImageBytes: ByteArray? = null

    /** Acción pendiente al abrir la app desde una notificación (p. ej. abrir el SOS). */
    private var launchAction: String? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        launchAction = intent?.getStringExtra(EXTRA_ACTION)
        showOverLock(launchAction == "wake")
        if (Build.VERSION.SDK_INT >= 33 &&
            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
        ) {
            requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 77)
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        intent.getStringExtra(EXTRA_ACTION)?.let {
            launchAction = it
            if (it == "wake") showOverLock(true)
            channel?.invokeMethod("launchActionAvailable", null)
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val ch = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
        channel = ch
        ch.setMethodCallHandler { call, result ->
            when (call.method) {
                "startProtection" -> {
                    val consent = VpnService.prepare(this)
                    if (consent != null) {
                        // Primera vez: Android pide permiso para crear la VPN.
                        pendingStart = result
                        startActivityForResult(consent, vpnRequestCode)
                    } else {
                        BlockerVpnService.start(this)
                        result.success(true)
                    }
                }

                "stopProtection" -> {
                    BlockerVpnService.stop(this)
                    result.success(true)
                }

                "getStatus" -> {
                    val prefs = prefs()
                    result.success(
                        mapOf(
                            "active" to BlockerVpnService.isRunning,
                            "enabled" to prefs.getBoolean(BlockerVpnService.KEY_ENABLED, false),
                            "blockedCount" to prefs.getLong(BlockerVpnService.KEY_BLOCKED, 0),
                            "revokedAt" to prefs.getLong(BlockerVpnService.KEY_REVOKED, 0),
                            "guardEnabled" to GuardAccessibilityService.isEnabled(this),
                            "batteryOk" to VpnWatchdog.isIgnoringBattery(this),
                            "restarts" to VpnWatchdog.restarts(this),
                            "maker" to Build.MANUFACTURER.lowercase(),
                        ),
                    )
                }

                "setCustomDomains" -> {
                    val domains = call.argument<List<String>>("domains") ?: emptyList()
                    Blocklist.saveCustom(this, domains)
                    result.success(true)
                }

                "openVpnSettings" -> {
                    try {
                        startActivity(Intent(Settings.ACTION_VPN_SETTINGS))
                    } catch (_: Exception) {
                        startActivity(Intent(Settings.ACTION_WIRELESS_SETTINGS))
                    }
                    result.success(true)
                }

                "setGuardConfig" -> {
                    @Suppress("UNCHECKED_CAST")
                    val apps = (call.argument<Map<String, String>>("apps") ?: emptyMap())
                    GuardConfig.save(
                        this,
                        keywords = call.argument<List<String>>("keywords") ?: emptyList(),
                        apps = apps,
                        nightStart = call.argument<Number>("nightStart")?.toInt() ?: (23 * 60),
                        nightEnd = call.argument<Number>("nightEnd")?.toInt() ?: (6 * 60),
                        openFrom = call.argument<Number>("openFrom")?.toLong() ?: 0L,
                        openUntil = call.argument<Number>("openUntil")?.toLong() ?: 0L,
                    )
                    result.success(true)
                }

                "getLaunchableApps" -> {
                    val pm = packageManager
                    val launcher = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER)
                    val apps = pm.queryIntentActivities(launcher, 0)
                        .map { it.activityInfo.packageName to it.loadLabel(pm).toString() }
                        .filter { it.first != packageName }
                        .distinctBy { it.first }
                        .sortedBy { it.second.lowercase() }
                        .map { mapOf("package" to it.first, "label" to it.second) }
                    result.success(apps)
                }

                "openAccessibilitySettings" -> {
                    startActivity(Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS))
                    result.success(true)
                }

                "openAppInfo" -> {
                    startActivity(
                        Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:$packageName")),
                    )
                    result.success(true)
                }

                "canInstallUpdates" -> result.success(ApkInstaller.canInstall(this))

                "openInstallSettings" -> {
                    ApkInstaller.openPermissionSettings(this)
                    result.success(true)
                }

                "installUpdate" -> {
                    val path = call.argument<String>("path") ?: ""
                    Thread {
                        val error = try {
                            ApkInstaller.install(this, path)
                            null
                        } catch (e: Exception) {
                            e.message ?: e.toString()
                        }
                        runOnUiThread {
                            if (error == null) result.success(true) else result.error("install", error, null)
                        }
                    }.start()
                }

                "setDisableNotice" -> {
                    DisableNotice.set(
                        this,
                        openFrom = call.argument<Number>("openFrom")?.toLong() ?: 0L,
                        openUntil = call.argument<Number>("openUntil")?.toLong() ?: 0L,
                        texts = call.argument<List<String>>("notice") ?: emptyList(),
                    )
                    result.success(true)
                }

                "requestIgnoreBattery" -> {
                    val ok = try {
                        @android.annotation.SuppressLint("BatteryLife")
                        val i = Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS, Uri.parse("package:$packageName"))
                        startActivity(i)
                        true
                    } catch (_: Exception) {
                        try {
                            startActivity(Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS))
                            true
                        } catch (_: Exception) {
                            false
                        }
                    }
                    result.success(ok)
                }

                "openAutostart" -> result.success(openAutostart())

                "getAlarmSound" -> result.success(FocusMode.alarmSoundTitle(this))

                "pickAlarmSound" -> {
                    pendingAlarmSound?.success(null)
                    pendingAlarmSound = result
                    val intent = Intent(RingtoneManager.ACTION_RINGTONE_PICKER)
                        .putExtra(RingtoneManager.EXTRA_RINGTONE_TYPE, RingtoneManager.TYPE_ALARM)
                        .putExtra(RingtoneManager.EXTRA_RINGTONE_TITLE, "Sonido de la alarma")
                        .putExtra(RingtoneManager.EXTRA_RINGTONE_SHOW_DEFAULT, true)
                        .putExtra(RingtoneManager.EXTRA_RINGTONE_SHOW_SILENT, true)
                        .putExtra(RingtoneManager.EXTRA_RINGTONE_DEFAULT_URI, Settings.System.DEFAULT_ALARM_ALERT_URI)
                        .putExtra(
                            RingtoneManager.EXTRA_RINGTONE_EXISTING_URI,
                            if (FocusMode.alarmSoundIsDefault(this)) Settings.System.DEFAULT_ALARM_ALERT_URI else FocusMode.alarmSound(this),
                        )
                    try {
                        startActivityForResult(intent, alarmSoundCode)
                    } catch (_: Exception) {
                        pendingAlarmSound = null
                        result.success(null)
                    }
                }

                "focusCompleted" -> {
                    FocusMode.complete(this, call.argument<Boolean>("alarm") ?: true)
                    result.success(true)
                }

                "getSteps" -> {
                    val reply = {
                        result.success(
                            mapOf(
                                "available" to Steps.available(this),
                                "permitted" to Steps.permitted(this),
                                "days" to Steps.days(this),
                            ),
                        )
                    }
                    Steps.schedule(this)
                    Steps.sample(this) { reply() }
                }

                "importNativeBackup" -> {
                    call.argument<String>("steps")?.let { Steps.importDays(this, it) }
                    call.argument<String>("sleepLog")?.let { SleepMode.importLog(this, it) }
                    result.success(true)
                }

                "requestStepsPermission" -> {
                    if (Steps.permitted(this) || Build.VERSION.SDK_INT < 29) {
                        result.success(true)
                    } else {
                        pendingStepsPermission?.success(false)
                        pendingStepsPermission = result
                        requestPermissions(arrayOf(Manifest.permission.ACTIVITY_RECOGNITION), stepsPermissionCode)
                    }
                }

                "startLiveSteps" -> result.success(Steps.startLive(this))

                "liveSteps" -> result.success(Steps.liveCount())

                "stopLiveSteps" -> {
                    Steps.stopLive(this)
                    result.success(true)
                }

                "setSleepConfig" -> {
                    SleepMode.save(this, call.argument<String>("json"))
                    result.success(true)
                }

                "getSleepState" -> {
                    val s = SleepMode.status(this)
                    if (s["ringing"] == null) showOverLock(false)
                    result.success(s)
                }

                "submitWakeCode" -> {
                    val ok = SleepMode.submitCode(this, call.argument<String>("code") ?: "")
                    if (ok) showOverLock(false)
                    result.success(ok)
                }

                "confirmAwake" -> {
                    val ok = SleepMode.confirmAwake(this)
                    if (ok) showOverLock(false)
                    result.success(ok)
                }

                "openFullScreenSettings" -> {
                    try {
                        if (Build.VERSION.SDK_INT >= 34) {
                            startActivity(Intent(Settings.ACTION_MANAGE_APP_USE_FULL_SCREEN_INTENT, Uri.parse("package:$packageName")))
                        } else {
                            startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:$packageName")))
                        }
                    } catch (_: Exception) {
                        startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:$packageName")))
                    }
                    result.success(true)
                }

                "saveImage" -> {
                    pendingImage?.success(false)
                    pendingImage = result
                    pendingImageBytes = call.argument<ByteArray>("bytes")
                    val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                        addCategory(Intent.CATEGORY_OPENABLE)
                        type = "image/png"
                        putExtra(Intent.EXTRA_TITLE, call.argument<String>("fileName") ?: "focus-qr.png")
                    }
                    startActivityForResult(intent, imageSaveCode)
                }

                "setFocusSession" -> {
                    FocusMode.save(this, call.argument<String>("json"))
                    result.success(true)
                }

                "setUpdateCheck" -> {
                    UpdateCheck.setEnabled(this, call.argument<Boolean>("enabled") ?: true)
                    result.success(true)
                }

                "setReminders" -> {
                    Reminders.setAll(this, call.argument<String>("json") ?: "[]")
                    result.success(true)
                }

                "getBlockLog" -> result.success(BlockLog.all(this))

                "consumeLaunchAction" -> {
                    result.success(launchAction)
                    launchAction = null
                }

                "updateWidget" -> {
                    val start = call.argument<Number>("streakStart")?.toLong() ?: 0L
                    prefs().edit().putLong(StreakWidget.KEY_STREAK_START, start).apply()
                    StreakWidget.updateAll(this)
                    Reminders.scheduleAll(this) // los logros dependen del inicio de la racha
                    result.success(true)
                }

                "canAuthenticate" -> result.success(canAuthenticate())

                "authenticate" -> authenticate(call.argument<String>("reason") ?: "Desbloquea Focus", result)

                // Copia de seguridad: el usuario elige dónde guardarla / qué archivo abrir.
                "saveBackup" -> {
                    pendingBackup?.success(false)
                    pendingBackup = result
                    pendingBackupContent = call.argument<String>("content") ?: ""
                    val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                        addCategory(Intent.CATEGORY_OPENABLE)
                        type = "application/octet-stream"
                        putExtra(Intent.EXTRA_TITLE, call.argument<String>("fileName") ?: "focus.focus")
                    }
                    startActivityForResult(intent, backupSaveCode)
                }

                "openBackup" -> {
                    pendingBackup?.success(null)
                    pendingBackup = result
                    val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                        addCategory(Intent.CATEGORY_OPENABLE)
                        type = "*/*"
                    }
                    startActivityForResult(intent, backupOpenCode)
                }

                else -> result.notImplemented()
            }
        }
    }

    // ---------- Contacto de emergencia ----------

    // ---------- Bloqueo con huella / PIN ----------

    private fun canAuthenticate(): Boolean {
        if (Build.VERSION.SDK_INT < 29) return false
        if (Build.VERSION.SDK_INT >= 30) {
            try {
                val bm = getSystemService(BiometricManager::class.java)
                if (bm != null && bm.canAuthenticate(
                        BiometricManager.Authenticators.BIOMETRIC_STRONG or BiometricManager.Authenticators.DEVICE_CREDENTIAL,
                    ) == BiometricManager.BIOMETRIC_SUCCESS
                ) {
                    return true
                }
            } catch (_: Exception) {
                // seguimos con la comprobación del bloqueo de pantalla
            }
        }
        // Con huella, PIN, patrón o contraseña configurados, el dispositivo es "seguro".
        return (getSystemService(Context.KEYGUARD_SERVICE) as KeyguardManager).isDeviceSecure
    }

    private fun authenticate(subtitle: String, result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < 29) {
            result.success(false)
            return
        }
        val builder = BiometricPrompt.Builder(this)
            .setTitle("Focus")
            .setSubtitle(subtitle)
        if (Build.VERSION.SDK_INT >= 30) {
            builder.setAllowedAuthenticators(
                BiometricManager.Authenticators.BIOMETRIC_STRONG or BiometricManager.Authenticators.DEVICE_CREDENTIAL,
            )
        } else {
            @Suppress("DEPRECATION")
            builder.setDeviceCredentialAllowed(true)
        }
        var replied = false
        try {
            builder.build().authenticate(
                CancellationSignal(),
                mainExecutor,
                object : BiometricPrompt.AuthenticationCallback() {
                    override fun onAuthenticationSucceeded(r: BiometricPrompt.AuthenticationResult?) {
                        if (!replied) {
                            replied = true
                            result.success(true)
                        }
                    }

                    override fun onAuthenticationError(errorCode: Int, errString: CharSequence?) {
                        if (!replied) {
                            replied = true
                            result.success(false)
                        }
                    }
                },
            )
        } catch (_: Exception) {
            if (!replied) {
                replied = true
                result.success(false)
            }
        }
    }

    private fun prefs() = getSharedPreferences(BlockerVpnService.PREFS, Context.MODE_PRIVATE)

    /** Solo mientras suena el despertador Focus se muestra encima del bloqueo. */
    private fun showOverLock(on: Boolean) {
        if (Build.VERSION.SDK_INT >= 27) {
            setShowWhenLocked(on)
            setTurnScreenOn(on)
        } else {
            @Suppress("DEPRECATION")
            val flags = android.view.WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or
                android.view.WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON
            if (on) window.addFlags(flags) else window.clearFlags(flags)
        }
    }

    /** Gestor de inicio automático del fabricante; si no existe, la información de la app. */
    private fun openAutostart(): Boolean {
        val candidates = listOf(
            ComponentName("com.transsion.phonemaster", "com.cyin.himgr.autostart.AutoStartActivity"), // Infinix, Tecno, itel
            ComponentName("com.miui.securitycenter", "com.miui.permcenter.autostart.AutoStartManagementActivity"), // Xiaomi
            ComponentName("com.coloros.safecenter", "com.coloros.safecenter.permission.startup.StartupAppListActivity"), // Oppo
            ComponentName("com.vivo.permissionmanager", "com.vivo.permissionmanager.activity.BgStartUpManagerActivity"), // Vivo
            ComponentName("com.huawei.systemmanager", "com.huawei.systemmanager.startupmgr.ui.StartupNormalAppListActivity"),
        )
        for (cn in candidates) {
            try {
                startActivity(Intent().setComponent(cn).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                return true
            } catch (_: Exception) {
            }
        }
        return try {
            startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:$packageName")))
            false
        } catch (_: Exception) {
            false
        }
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == stepsPermissionCode) {
            val ok = Steps.permitted(this)
            if (ok) {
                Steps.sample(this)
                Steps.schedule(this)
            }
            pendingStepsPermission?.success(ok)
            pendingStepsPermission = null
        }
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == vpnRequestCode) {
            val granted = resultCode == Activity.RESULT_OK
            if (granted) BlockerVpnService.start(this)
            pendingStart?.success(granted)
            pendingStart = null
        }
        if (requestCode == alarmSoundCode) {
            val result = pendingAlarmSound ?: return
            pendingAlarmSound = null
            if (resultCode != Activity.RESULT_OK || data == null) {
                result.success(null) // canceló: se queda como estaba
                return
            }
            @Suppress("DEPRECATION")
            val uri = data.getParcelableExtra<Uri>(RingtoneManager.EXTRA_RINGTONE_PICKED_URI)
            val isDefault = uri != null && uri == Settings.System.DEFAULT_ALARM_ALERT_URI
            FocusMode.setAlarmSound(this, uri, isDefault)
            result.success(FocusMode.alarmSoundTitle(this))
        }
        if (requestCode == imageSaveCode) {
            val result = pendingImage ?: return
            pendingImage = null
            val bytes = pendingImageBytes
            pendingImageBytes = null
            val uri = if (resultCode == Activity.RESULT_OK) data?.data else null
            if (uri == null || bytes == null) {
                result.success(false)
                return
            }
            val ok = try {
                contentResolver.openOutputStream(uri)?.use { it.write(bytes) } != null
            } catch (_: Exception) {
                false
            }
            result.success(ok)
        }
        if (requestCode == backupSaveCode || requestCode == backupOpenCode) {
            val result = pendingBackup ?: return
            pendingBackup = null
            val uri = if (resultCode == Activity.RESULT_OK) data?.data else null
            if (requestCode == backupSaveCode) {
                val content = pendingBackupContent
                pendingBackupContent = null
                // "cancelled" si no eligió lugar; true/false según se pudo escribir.
                if (uri == null || content == null) result.success("cancelled")
                else result.success(Backup.write(this, uri, content))
            } else {
                // null si canceló; "" si el archivo no es una copia válida.
                if (uri == null) result.success(null)
                else result.success(Backup.read(this, uri) ?: "")
            }
        }
    }
}
