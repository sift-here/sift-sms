package link.vjlabs.sift.sms

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/**
 * Sift SMS debug builds only (src/debug): posts the notification an incoming SMS
 * would get, so the OTP pop-up can be tried on a phone without a SIM. Nothing is written
 * to the SMS store. The app id and the class's package differ, so name the class in full:
 *
 *   adb shell am broadcast -n here.sift.sms/link.vjlabs.sift.sms.DebugNotifyReceiver \
 *     --es address AD-TESTER-S --es body "Your OTP is 553201. Valid for 10 mins"
 */
class DebugNotifyReceiver : BroadcastReceiver() {
  override fun onReceive(context: Context, intent: Intent) {
    val address = intent.getStringExtra("address") ?: "AD-TESTER-S"
    val body = intent.getStringExtra("body") ?: return
    Notifier(context).showIncoming(address, body, subId = null, row = null, saved = true)
  }
}
