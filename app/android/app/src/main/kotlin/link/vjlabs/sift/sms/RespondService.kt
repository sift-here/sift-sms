package link.vjlabs.sift.sms

import android.app.Service
import android.content.Intent
import android.net.Uri
import android.os.IBinder
import android.telephony.SubscriptionManager
import android.telephony.TelephonyManager
import android.util.Log

/**
 * "Reply with a message" when you decline a call. Android sends the chosen text here
 * once Sift SMS is the SMS app. It goes out on the SIM the call came in on when Android says which,
 * else the SIM that number last texted you on, else the default. A failure
 * posts "Not sent".
 */
class RespondService : Service() {
  override fun onBind(intent: Intent?): IBinder? = null

  override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
    try {
      if (intent?.action == TelephonyManager.ACTION_RESPOND_VIA_MESSAGE) {
        val to = intent.data?.schemeSpecificPart?.let(Uri::decode)?.split(';', ',')?.firstOrNull()
        val text = intent.getStringExtra(Intent.EXTRA_TEXT)?.trim()
        if (!to.isNullOrBlank() && !text.isNullOrEmpty()) {
          val fromCall = callSub(intent)
          val sub = fromCall ?: SmsStore(contentResolver).lastSubFrom(to)?.takeIf(::isActive)
          // Which path ran, for the device check — never the number or the text.
          Log.i("SiftRespond", "quick reply: sim from " +
            when { fromCall != null -> "call"; sub != null -> "last SMS"; else -> "default" })
          try {
            SmsSender.send(this, to, text, sub, notifyIfFailed = true)
          } catch (e: Exception) {
            Log.e("SiftRespond", "respond failed", e)
            runCatching { Notifier(this).showNotSent(to, endsReply = false) }
          }
        }
      }
    } catch (e: Exception) {
      Log.e("SiftRespond", "respond failed", e)
    }
    stopSelf(startId)
    return START_NOT_STICKY
  }

  /**
   * A SIM from message history may be a card no longer in the phone (old or restored rows).
   * Unknown (no phone permission) counts as gone: the default SIM is the safe choice.
   */
  private fun isActive(sub: Int): Boolean = runCatching {
    getSystemService(SubscriptionManager::class.java)?.getActiveSubscriptionInfo(sub) != null
  }.getOrDefault(false)

  /** The call's SIM, if Telecom put it on the intent (key names differ by Android version). */
  private fun callSub(intent: Intent): Int? {
    for (key in SUB_KEYS) {
      if (intent.hasExtra(key)) intent.getIntExtra(key, -1).takeIf { it >= 0 }?.let { return it }
    }
    return null
  }

  private companion object {
    val SUB_KEYS = listOf(
      "android.telephony.extra.SUBSCRIPTION_INDEX", // SubscriptionManager.EXTRA_SUBSCRIPTION_INDEX
      "subscription", // older Telecom (PhoneConstants.SUBSCRIPTION_KEY)
    )
  }
}
