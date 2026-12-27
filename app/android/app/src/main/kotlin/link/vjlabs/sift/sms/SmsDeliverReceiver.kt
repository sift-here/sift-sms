package link.vjlabs.sift.sms

import android.content.BroadcastReceiver
import android.content.ContentUris
import android.content.Context
import android.content.Intent
import android.provider.Telephony
import android.telephony.SmsMessage
import android.util.Log

/**
 * Incoming SMS while Sift SMS is the phone's SMS app. Only the default app gets this
 * broadcast, and nobody else saves the message — so it is written to the store **first**, before
 * the notification or anything else that could fail. Sift SMS's own copy follows through the store
 * observer / the next sync.
 */
class SmsDeliverReceiver : BroadcastReceiver() {
  override fun onReceive(context: Context, intent: Intent) {
    if (intent.action != Telephony.Sms.Intents.SMS_DELIVER_ACTION) return
    val parts = Telephony.Sms.Intents.getMessagesFromIntent(intent)?.filterNotNull().orEmpty()
    if (parts.isEmpty()) return
    // One broadcast is one message (its parts, in order); keep the sender of the first part.
    val address = parts.first().displayOriginatingAddress ?: parts.first().originatingAddress ?: ""
    val body = parts.joinToString("") { it.displayMessageBody ?: it.messageBody ?: "" }
    val sentAt = parts.first().timestampMillis
    val subId = subIdOf(intent)
    // A flash SMS (class 0, meant to be shown straight on screen) is kept like any
    // other but arrives quietly and is marked. The store has no column for the class.
    // Read before the insert, so it must never throw: unknown counts as ordinary.
    val flash = runCatching {
      parts.any { it.messageClass == SmsMessage.MessageClass.CLASS_0 }
    }.getOrDefault(false)
    val store = SmsStore(context.contentResolver)

    // A refused or failing insert (full disk, a store that throws) still reaches you: the
    // notification then says "Not saved" and carries the text.
    val row = try {
      store.insertReceived(address, body, sentAt, subId)
    } catch (e: Throwable) {
      Log.e(TAG, "store threw on an incoming SMS: ${e.javaClass.simpleName}")
      null
    }
    if (row == null) {
      // Never log the text. The message reached no store: say so loudly in the notification.
      Log.e(TAG, "store refused an incoming SMS")
    } else if (flash) {
      try {
        // The date as the store keeps it: the mark must match the row Dart reads.
        val date = store.dateOf(row) ?: error("stored row has no date")
        FlashLog.of(context).add(ContentUris.parseId(row), date)
      } catch (e: Exception) {
        Log.e(TAG, "flash mark failed: ${e.javaClass.simpleName}") // the message is saved
      }
    }
    try {
      Notifier(context).showIncoming(address, body, subId, row, saved = row != null, flash = flash)
    } catch (e: Exception) {
      Log.e(TAG, "notification failed", e) // the message is already saved
    }
  }

  private companion object {
    const val TAG = "SiftSmsDeliver"

    /** The SIM the message came in on; the extra's name changed across Android versions. */
    fun subIdOf(intent: Intent): Int? {
      for (key in listOf(
        "android.telephony.extra.SUBSCRIPTION_INDEX",
        "subscription",
        "sub_id",
      )) {
        val v = intent.getIntExtra(key, -1)
        if (v >= 0) return v
      }
      return null
    }
  }
}
