package ps.dughri

import android.Manifest
import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.telecom.PhoneAccountHandle
import android.telecom.TelecomManager
import android.telephony.SubscriptionManager
import android.telephony.TelephonyManager
import android.view.WindowManager
import androidx.core.app.ActivityCompat
import androidx.core.app.NotificationCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

private const val REQUEST_DIAL = 71
private const val NOTE_ID = 1
private const val NOTE_CHANNEL = "carry"
private val USSD = Regex("^[*#][0-9*#]{0,60}#$")

class MainActivity : FlutterFragmentActivity() {
    private var pending: Pair<MethodCall, MethodChannel.Result>? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "ps.dughri/phone").setMethodCallHandler { call, result ->
            when (call.method) {
                "dial" -> askThenDial(call, result)
                "clear" -> {
                    getSystemService(NotificationManager::class.java).cancel(NOTE_ID)
                    result.success(null)
                }
                "secure" -> {
                    val on = call.argument<Boolean>("on") == true
                    if (on) window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
                    else window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun has(permission: String) =
        ContextCompat.checkSelfPermission(this, permission) == PackageManager.PERMISSION_GRANTED

    private fun askThenDial(call: MethodCall, result: MethodChannel.Result) {
        if (pending != null) {
            result.error("busy", "A call is already being placed", null)
            return
        }
        val wanted = mutableListOf(Manifest.permission.CALL_PHONE)
        // Only needed to choose a SIM.
        if ((call.argument<Int>("sim") ?: 0) > 0) wanted.add(Manifest.permission.READ_PHONE_STATE)
        if (Build.VERSION.SDK_INT >= 33) wanted.add(Manifest.permission.POST_NOTIFICATIONS)
        val missing = wanted.filterNot(::has)
        if (missing.isEmpty()) {
            dial(call, result)
        } else {
            pending = call to result
            ActivityCompat.requestPermissions(this, missing.toTypedArray(), REQUEST_DIAL)
        }
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != REQUEST_DIAL) return
        val (call, result) = pending ?: return
        pending = null
        dial(call, result)
    }

    private fun dial(call: MethodCall, result: MethodChannel.Result) {
        val code = call.argument<String>("code").orEmpty()
        // Second guard: nothing but a USSD string ever reaches the phone.
        if (!USSD.matches(code)) {
            result.error("bad_code", "Not a USSD code", null)
            return
        }
        try {
            remind(call.argument<String>("title").orEmpty(), call.argument<String>("text").orEmpty())
            val uri = Uri.fromParts("tel", code, null)
            if (has(Manifest.permission.CALL_PHONE)) {
                val intent = Intent(Intent.ACTION_CALL, uri)
                account(call.argument<Int>("sim") ?: 0)?.let {
                    intent.putExtra(TelecomManager.EXTRA_PHONE_ACCOUNT_HANDLE, it)
                }
                startActivity(intent)
                result.success("called")
            } else {
                startActivity(Intent(Intent.ACTION_DIAL, uri))
                result.success("dialer")
            }
        } catch (e: Exception) {
            result.error("dial_failed", e.message, null)
        }
    }

    /** The phone account for SIM slot 1 or 2, or null to let Android decide. */
    private fun account(sim: Int): PhoneAccountHandle? {
        if (sim < 1 || !has(Manifest.permission.READ_PHONE_STATE)) return null
        val accounts = getSystemService(TelecomManager::class.java).callCapablePhoneAccounts
        if (Build.VERSION.SDK_INT >= 30) {
            val wanted = getSystemService(SubscriptionManager::class.java)
                .activeSubscriptionInfoList?.firstOrNull { it.simSlotIndex == sim - 1 } ?: return null
            val telephony = getSystemService(TelephonyManager::class.java)
            return accounts.firstOrNull { telephony.getSubscriptionId(it) == wanted.subscriptionId }
        }
        return accounts.getOrNull(sim - 1)
    }

    /** Keeps the number and amount in view while the network's menu is open. */
    private fun remind(title: String, text: String) {
        if (Build.VERSION.SDK_INT >= 33 && !has(Manifest.permission.POST_NOTIFICATIONS)) return
        val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (Build.VERSION.SDK_INT >= 26) {
            manager.createNotificationChannel(
                NotificationChannel(NOTE_CHANNEL, "تفاصيل التحويل", NotificationManager.IMPORTANCE_HIGH)
            )
        }
        val note = NotificationCompat.Builder(this, NOTE_CHANNEL)
            .setSmallIcon(R.drawable.ic_stat)
            .setContentTitle(title)
            .setContentText(text)
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .setVisibility(NotificationCompat.VISIBILITY_PRIVATE)
            .setTimeoutAfter(5 * 60 * 1000L)
            .build()
        manager.notify(NOTE_ID, note)
    }
}
