package link.vjlabs.sift.sms

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/**
 * An MMS notice while Sift SMS is the SMS app. Sift SMS doesn't download or store MMS yet, so
 * it only tells you one arrived.
 */
class MmsReceiver : BroadcastReceiver() {
  override fun onReceive(context: Context, intent: Intent) {
    runCatching { Notifier(context).showMmsNotice() }
  }
}
