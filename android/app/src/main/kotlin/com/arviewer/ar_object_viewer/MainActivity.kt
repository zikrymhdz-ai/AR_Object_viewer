package com.arviewer.ar_object_viewer

import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import android.os.Handler
import android.os.Looper
import com.google.ar.core.ArCoreApk
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    companion object {
        private const val CHANNEL = "com.arviewer.ar_object_viewer/ar_support"
        private const val ARCORE_PACKAGE = "com.google.ar.core"
        private const val MAX_AVAILABILITY_ATTEMPTS = 20
        private const val AVAILABILITY_RETRY_DELAY_MS = 150L
    }

    private val mainHandler = Handler(Looper.getMainLooper())

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "checkArSupport" -> checkArSupport(result)
                    "openArCoreInstall" -> result.success(openArCoreInstall())
                    else -> result.notImplemented()
                }
            }
    }

    /**
     * Asks ARCore whether this device can run AR and whether the ARCore APK is
     * installed. `checkAvailability` can answer UNKNOWN_CHECKING for a short
     * while on first call, so unknown states are retried a few times before
     * reporting `unsupported`.
     */
    private fun checkArSupport(result: MethodChannel.Result) {
        var attempts = 0

        fun poll() {
            val availability = try {
                ArCoreApk.getInstance().checkAvailability(this)
            } catch (e: Exception) {
                result.success("unsupported")
                return
            }

            when (availability) {
                ArCoreApk.Availability.SUPPORTED_INSTALLED -> result.success("supported")
                ArCoreApk.Availability.SUPPORTED_NOT_INSTALLED -> result.success("needsInstall")
                ArCoreApk.Availability.SUPPORTED_APK_TOO_OLD -> result.success("needsInstall")
                ArCoreApk.Availability.UNSUPPORTED_DEVICE_NOT_CAPABLE -> result.success("unsupported")
                ArCoreApk.Availability.UNKNOWN_ERROR -> result.success("unsupported")
                ArCoreApk.Availability.UNKNOWN_TIMED_OUT -> result.success("unsupported")
                ArCoreApk.Availability.UNKNOWN_CHECKING -> {
                    attempts += 1
                    if (attempts >= MAX_AVAILABILITY_ATTEMPTS) {
                        result.success("unsupported")
                    } else {
                        mainHandler.postDelayed({ poll() }, AVAILABILITY_RETRY_DELAY_MS)
                    }
                }
                else -> result.success("unsupported")
            }
        }

        poll()
    }

    /**
     * Opens the Play Store page for Google Play Services for AR (ARCore),
     * falling back to the web listing when no Play Store app is available.
     */
    private fun openArCoreInstall(): Boolean {
        val marketIntent = Intent(
            Intent.ACTION_VIEW,
            Uri.parse("market://details?id=$ARCORE_PACKAGE")
        ).apply { addFlags(Intent.FLAG_ACTIVITY_NEW_TASK) }

        return try {
            startActivity(marketIntent)
            true
        } catch (e: ActivityNotFoundException) {
            val webIntent = Intent(
                Intent.ACTION_VIEW,
                Uri.parse("https://play.google.com/store/apps/details?id=$ARCORE_PACKAGE")
            ).apply { addFlags(Intent.FLAG_ACTIVITY_NEW_TASK) }
            try {
                startActivity(webIntent)
                true
            } catch (e2: ActivityNotFoundException) {
                false
            }
        } catch (e: Exception) {
            false
        }
    }
}
