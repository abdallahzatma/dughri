package ps.dughri

import android.Manifest
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.ContactsContract.CommonDataKinds.Phone
import android.provider.Settings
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
private const val REQUEST_CONTACTS = 72
private const val NOTE_ID = 1
private const val NOTE_CHANNEL = "carry"
private val USSD = Regex("^[*#][0-9*#]{0,60}#$")

class MainActivity : FlutterFragmentActivity() {
    private var pending: Pair<MethodCall, MethodChannel.Result>? = null
    private var pendingContacts: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "ps.dughri/phone").setMethodCallHandler { call, result ->
            when (call.method) {
                "dial" -> askThenDial(call, result)
                "contacts" -> contacts(call.argument<Boolean>("ask") == true, result)
                "appSettings" -> try {
                    startActivity(
                        Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", packageName, null))
                    )
                    result.success(null)
                } catch (e: Exception) {
                    result.error("settings_failed", e.message, null)
                }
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
        if (requestCode == REQUEST_CONTACTS) {
            val result = pendingContacts ?: return
            pendingContacts = null
            if (has(Manifest.permission.READ_CONTACTS)) readContacts(result) else result.success(null)
            return
        }
        if (requestCode != REQUEST_DIAL) return
        val (call, result) = pending ?: return
        pending = null
        dial(call, result)
    }

    /** Answers with the phone's contacts, or null if the user has not allowed reading them. */
    private fun contacts(ask: Boolean, result: MethodChannel.Result) {
        when {
            has(Manifest.permission.READ_CONTACTS) -> readContacts(result)
            !ask -> result.success(null)
            pendingContacts != null || pending != null -> result.error("busy", "A permission is already being asked", null)
            else -> {
                pendingContacts = result
                ActivityCompat.requestPermissions(this, arrayOf(Manifest.permission.READ_CONTACTS), REQUEST_CONTACTS)
            }
        }
    }

    private fun readContacts(result: MethodChannel.Result) {
        // Off the main thread: a phone can hold thousands of names.
        Thread {
            try {
                val rows = ArrayList<Map<String, String>>()
                contentResolver.query(
                    Phone.CONTENT_URI,
                    arrayOf(Phone.DISPLAY_NAME_PRIMARY, Phone.NUMBER),
                    null,
                    null,
                    Phone.SORT_KEY_PRIMARY,
                )?.use {
                    while (it.moveToNext()) {
                        rows.add(mapOf("name" to it.getString(0).orEmpty(), "number" to it.getString(1).orEmpty()))
                    }
                }
                runOnUiThread { result.success(rows) }
            } catch (e: Exception) {
                runOnUiThread { result.error("contacts_failed", e.message, null) }
            }
        }.start()
    }

    private fun dial(call: MethodCall, result: MethodChannel.Result) {
        val code = call.argument<String>("code").orEmpty()
        // Second guard: nothing but a USSD string ever reaches the phone.
        if (!USSD.matches(code)) {
            result.error("bad_code", "Not a USSD code", null)
            return
        }
        try {
            val sim = call.argument<Int>("sim") ?: 0
            val mayCall = has(Manifest.permission.CALL_PHONE)
            val account = if (mayCall) account(sim) else null
            // Never fall back to the other SIM: it can belong to another wallet.
            if (mayCall && sim > 0 && account == null) {
                val code = if (has(Manifest.permission.READ_PHONE_STATE)) "no_sim" else "sim_permission"
                result.error(code, "SIM $sim cannot be used", null)
                return
            }
            val number = call.argument<String>("number")
            number?.let { copyText(this, it) }
            remind(
                call.argument<String>("title").orEmpty(),
                call.argument<String>("text").orEmpty(),
                number,
                call.argument<String>("amount"),
            )
            val uri = Uri.fromParts("tel", code, null)
            if (mayCall) {
                val intent = Intent(Intent.ACTION_CALL, uri)
                account?.let { intent.putExtra(TelecomManager.EXTRA_PHONE_ACCOUNT_HANDLE, it) }
                startActivity(intent)
                result.success("called")
            } else {
                startActivity(Intent(Intent.ACTION_DIAL, uri))
                result.success("dialer")
            }
        } catch (e: Exception) {
            getSystemService(NotificationManager::class.java).cancel(NOTE_ID)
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
    private fun remind(title: String, text: String, number: String?, amount: String?) {
        if (Build.VERSION.SDK_INT >= 33 && !has(Manifest.permission.POST_NOTIFICATIONS)) return
        val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (Build.VERSION.SDK_INT >= 26) {
            manager.createNotificationChannel(
                NotificationChannel(NOTE_CHANNEL, "تفاصيل التحويل", NotificationManager.IMPORTANCE_HIGH)
            )
        }
        val builder = NotificationCompat.Builder(this, NOTE_CHANNEL)
            .setSmallIcon(R.drawable.ic_stat)
            .setContentTitle(title)
            .setContentText(text)
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .setVisibility(NotificationCompat.VISIBILITY_PRIVATE)
            .setTimeoutAfter(5 * 60 * 1000L)
        number?.let { builder.addAction(0, "انسخ الرقم", copyIntent(1, it)) }
        amount?.let { builder.addAction(0, "انسخ المبلغ", copyIntent(2, it)) }
        manager.notify(NOTE_ID, builder.build())
    }

    private fun copyIntent(id: Int, text: String) = PendingIntent.getBroadcast(
        this,
        id,
        Intent(this, CopyReceiver::class.java).putExtra(COPY_TEXT, text),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
    )
}

private const val COPY_TEXT = "text"

private fun copyText(context: Context, text: String) =
    context.getSystemService(ClipboardManager::class.java).setPrimaryClip(ClipData.newPlainText("dughri", text))

/** The reminder's copy buttons, so the number and amount can be pasted into the network's menu. */
class CopyReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        intent.getStringExtra(COPY_TEXT)?.let { copyText(context, it) }
    }
}
