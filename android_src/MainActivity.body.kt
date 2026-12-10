import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageInfo
import android.content.pm.PackageInstaller
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.security.MessageDigest

// FlutterFragmentActivity is required by local_auth (biometrics).
// The "fawri/update" channel backs the in-app updater (lib/updater.dart).
class MainActivity : FlutterFragmentActivity() {
    private val statusAction = "fawri.update.INSTALL_STATUS"
    private var statusReceiver: BroadcastReceiver? = null
    private var channel: MethodChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val ch = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "fawri/update")
        channel = ch
        ch.setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "ownVersion" -> result.success(ownVersion())
                    "cacheDir" -> result.success(cacheDir.absolutePath)
                    "apkInfo" -> result.success(apkInfo(call.argument<String>("path") ?: ""))
                    "canInstall" -> result.success(
                        Build.VERSION.SDK_INT < Build.VERSION_CODES.O || packageManager.canRequestPackageInstalls()
                    )
                    "openInstallSettings" -> {
                        openInstallSettings()
                        result.success(true)
                    }
                    "install" -> {
                        install(call.argument<String>("path") ?: "")
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            } catch (e: Exception) {
                result.error("update_error", e.message ?: e.toString(), null)
            }
        }
    }

    @Suppress("DEPRECATION")
    private fun sigFlags(): Int =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) PackageManager.GET_SIGNING_CERTIFICATES
        else PackageManager.GET_SIGNATURES

    @Suppress("DEPRECATION")
    private fun codeOf(pi: PackageInfo): Long =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) pi.longVersionCode else pi.versionCode.toLong()

    // SHA-256 fingerprint (hex) of the APK signing certificate, or null when it cannot be read.
    @Suppress("DEPRECATION")
    private fun certOf(pi: PackageInfo?): String? {
        if (pi == null) return null
        val sigs = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) pi.signingInfo?.apkContentsSigners else pi.signatures
        if (sigs == null || sigs.isEmpty()) return null
        val d = MessageDigest.getInstance("SHA-256").digest(sigs[0].toByteArray())
        return d.joinToString("") { "%02x".format(it) }
    }

    @Suppress("DEPRECATION")
    private fun ownVersion(): Map<String, Any?> {
        val pi = packageManager.getPackageInfo(packageName, sigFlags())
        return mapOf(
            "package" to packageName,
            "versionCode" to codeOf(pi),
            "versionName" to pi.versionName,
            "cert" to certOf(pi)
        )
    }

    @Suppress("DEPRECATION")
    private fun apkInfo(path: String): Map<String, Any?> {
        val pi = packageManager.getPackageArchiveInfo(path, sigFlags()) ?: return mapOf("ok" to false)
        return mapOf(
            "ok" to true,
            "package" to pi.packageName,
            "versionCode" to codeOf(pi),
            "versionName" to pi.versionName,
            "cert" to certOf(pi)
        )
    }

    private fun openInstallSettings() {
        val i = Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, Uri.parse("package:$packageName"))
        i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        startActivity(i)
    }

    // Uses the official PackageInstaller: Android always shows its own confirmation screen (no silent install).
    private fun install(path: String) {
        val f = File(path)
        if (!f.exists()) throw IllegalStateException("apk missing")
        val installer = packageManager.packageInstaller
        val params = PackageInstaller.SessionParams(PackageInstaller.SessionParams.MODE_FULL_INSTALL)
        params.setAppPackageName(packageName)
        val id = installer.createSession(params)
        val session = installer.openSession(id)
        try {
            f.inputStream().use { input ->
                session.openWrite("fawri_update.apk", 0, f.length()).use { out ->
                    input.copyTo(out)
                    session.fsync(out)
                }
            }
            registerStatusReceiver()
            val intent = Intent(statusAction).setPackage(packageName)
            var flags = PendingIntent.FLAG_UPDATE_CURRENT
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) flags = flags or PendingIntent.FLAG_MUTABLE
            val pending = PendingIntent.getBroadcast(this, id, intent, flags)
            session.commit(pending.intentSender)
        } catch (e: Exception) {
            session.abandon()
            throw e
        } finally {
            session.close()
        }
    }

    private fun registerStatusReceiver() {
        statusReceiver?.let {
            try {
                unregisterReceiver(it)
            } catch (e: Exception) {
            }
        }
        val r = object : BroadcastReceiver() {
            @Suppress("DEPRECATION")
            override fun onReceive(c: Context, i: Intent) {
                val status = i.getIntExtra(PackageInstaller.EXTRA_STATUS, -999)
                when (status) {
                    PackageInstaller.STATUS_PENDING_USER_ACTION -> {
                        val confirm = i.getParcelableExtra<Intent>(Intent.EXTRA_INTENT)
                        if (confirm != null) {
                            confirm.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            c.startActivity(confirm)
                        }
                    }
                    PackageInstaller.STATUS_SUCCESS -> {
                    }
                    else -> {
                        val msg = i.getStringExtra(PackageInstaller.EXTRA_STATUS_MESSAGE) ?: ""
                        channel?.invokeMethod("installResult", mapOf("status" to status, "message" to msg))
                    }
                }
            }
        }
        statusReceiver = r
        val filter = IntentFilter(statusAction)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            registerReceiver(r, filter, Context.RECEIVER_NOT_EXPORTED)
        } else {
            registerReceiver(r, filter)
        }
    }

    override fun onDestroy() {
        statusReceiver?.let {
            try {
                unregisterReceiver(it)
            } catch (e: Exception) {
            }
        }
        super.onDestroy()
    }
}
