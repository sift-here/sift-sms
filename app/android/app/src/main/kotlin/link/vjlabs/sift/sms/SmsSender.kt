package link.vjlabs.sift.sms

import android.app.Activity
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.ContentUris
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Telephony
import android.telephony.SmsManager

/**
 * Sends an SMS on a chosen SIM. As the default app, Sift SMS writes the message to the
 * store itself: "outbox" (sending) first, then sent or failed when the radio reports back
 * ([SmsSentReceiver]). Long messages go out in parts and count as sent when the last part is.
 */
object SmsSender {

  /**
   * Returns the stored message's id. Throws if the store refused the row. [notifyIfFailed]: a
   * send from outside Sift SMS's screens (notification reply, quick reply) posts "Not sent" when
   * the radio reports failure, since nobody is looking at the chat.
   */
  fun send(
    context: Context,
    address: String,
    body: String,
    subId: Int?,
    notifyIfFailed: Boolean = false,
  ): Long {
    val store = SmsStore(context.contentResolver)
    val row = store.insertOutgoing(address, body, subId)
      ?: throw IllegalStateException("The SMS store refused the message (is Sift SMS the SMS app?)")
    transmit(context, row, address, body, subId, notifyIfFailed)
    return ContentUris.parseId(row)
  }

  /** Sends a stored (failed) message again on its own row. */
  fun resend(context: Context, id: Long) {
    val store = SmsStore(context.contentResolver)
    val (address, body, subId) = store.outgoing(id)
      ?: throw IllegalArgumentException("No message $id")
    val row = SmsStore.rowOf(id)
    // Dated now, like a new send: the start-up sweep for stuck "sending" rows must
    // never take a Retry still in flight for one.
    store.markResending(row)
    transmit(context, row, address, body, subId, notifyIfFailed = false)
  }

  private fun transmit(
    context: Context,
    row: Uri,
    address: String,
    body: String,
    subId: Int?,
    notifyIfFailed: Boolean,
  ) {
    val id = ContentUris.parseId(row)
    var date = 0L
    try {
      // Everything that can throw sits inside the try: a message must never stay "sending"
      // because of a failure before the radio was even asked.
      val manager = managerFor(context, subId)
      val parts = manager.divideMessage(body)
      date = SmsStore(context.contentResolver).dateOf(row) ?: 0L
      DeliveryLog.of(context).started(id, date)
      transmitParts(context, manager, row, id, date, address, body, parts, notifyIfFailed)
    } catch (e: Exception) {
      SmsStore(context.contentResolver).setType(row, Telephony.Sms.MESSAGE_TYPE_FAILED)
      runCatching { DeliveryLog.of(context).failed(id, date) }
      throw e
    }
  }

  private fun transmitParts(
    context: Context,
    manager: SmsManager,
    row: Uri,
    id: Long,
    date: Long,
    address: String,
    body: String,
    parts: ArrayList<String>,
    notifyIfFailed: Boolean,
  ) {
    // Mutable: Android adds the result and the delivery report (pdu, format) to these. The
    // intent names Sift SMS's own receiver, so nobody else can change where it goes.
    val flags = PendingIntent.FLAG_MUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
    val sent = ArrayList<PendingIntent>(parts.size)
    val delivered = ArrayList<PendingIntent>(parts.size)
    for (i in parts.indices) {
      val intent = Intent(context, SmsSentReceiver::class.java)
        .setAction(ACTION_SENT)
        .setData(row)
        .putExtra(EXTRA_PART, i)
        .putExtra(EXTRA_PARTS, parts.size)
        .putExtra(EXTRA_DATE, date)
        .apply { if (notifyIfFailed) putExtra(EXTRA_NOTIFY_ADDRESS, address) }
      sent += PendingIntent.getBroadcast(context, (id * 64 + i).toInt(), intent, flags)
      // Ask the carrier for a delivery report (one per part).
      delivered += PendingIntent.getBroadcast(
        context, (id * 64 + 32 + i).toInt(), Intent(intent).setAction(ACTION_DELIVERED), flags,
      )
    }
    if (parts.size == 1) {
      manager.sendTextMessage(address, null, body, sent[0], delivered[0])
    } else {
      manager.sendMultipartTextMessage(address, null, parts, sent, delivered)
    }
  }

  @Suppress("DEPRECATION")
  private fun managerFor(context: Context, subId: Int?): SmsManager =
    if (Build.VERSION.SDK_INT >= 31) {
      val base = context.getSystemService(SmsManager::class.java)
      if (subId != null) base.createForSubscriptionId(subId) else base
    } else {
      if (subId != null) SmsManager.getSmsManagerForSubscriptionId(subId) else SmsManager.getDefault()
    }

  const val ACTION_SENT = "link.vjlabs.sift.SMS_SENT"
  const val ACTION_DELIVERED = "link.vjlabs.sift.SMS_DELIVERED"
  const val EXTRA_DATE = "date"
  const val EXTRA_PART = "part"
  const val EXTRA_PARTS = "parts"
  /** Present only on background sends: who to name in the "Not sent" notice. */
  const val EXTRA_NOTIFY_ADDRESS = "notify_address"
}

/**
 * The radio's answer for one part of a sent message, and the carrier's delivery report for it
 * (not exported). Times go to [DeliveryLog]; the store's type and status follow.
 */
class SmsSentReceiver : BroadcastReceiver() {
  override fun onReceive(context: Context, intent: Intent) {
    val row = intent.data ?: return
    val part = intent.getIntExtra(SmsSender.EXTRA_PART, 0)
    val parts = intent.getIntExtra(SmsSender.EXTRA_PARTS, 1)
    val date = intent.getLongExtra(SmsSender.EXTRA_DATE, 0L)
    val id = ContentUris.parseId(row)
    val store = SmsStore(context.contentResolver)
    val log = DeliveryLog.of(context)
    if (intent.action == SmsSender.ACTION_DELIVERED) {
      // Delivered when the last part's report says so; a failed report marks it failed.
      val status = deliveryStatus(intent)
      if (status == Telephony.Sms.STATUS_FAILED) {
        log.failed(id, date)
        store.setStatus(row, Telephony.Sms.STATUS_FAILED)
      } else if (part == parts - 1 && status == Telephony.Sms.STATUS_COMPLETE) {
        log.delivered(id, date, System.currentTimeMillis())
        store.setStatus(row, Telephony.Sms.STATUS_COMPLETE)
      }
      return
    }
    when {
      resultCode != Activity.RESULT_OK -> {
        // One notice per message, not per failed part.
        val firstFailure = store.typeOf(row) != Telephony.Sms.MESSAGE_TYPE_FAILED
        store.setType(row, Telephony.Sms.MESSAGE_TYPE_FAILED)
        log.failed(id, date)
        val notify = intent.getStringExtra(SmsSender.EXTRA_NOTIFY_ADDRESS)
        if (firstFailure && notify != null) {
          runCatching { Notifier(context).showNotSent(notify, endsReply = false) }
        }
      }
      // An earlier part that failed keeps the message failed.
      part == parts - 1 && store.typeOf(row) != Telephony.Sms.MESSAGE_TYPE_FAILED -> {
        store.setType(row, Telephony.Sms.MESSAGE_TYPE_SENT)
        log.sent(id, date, System.currentTimeMillis())
      }
    }
  }

  /** The delivery report's verdict: complete, still pending, or failed. */
  private fun deliveryStatus(intent: Intent): Int {
    val pdu = intent.getByteArrayExtra("pdu") ?: return Telephony.Sms.STATUS_COMPLETE
    val format = intent.getStringExtra("format") ?: "3gpp"
    val raw = android.telephony.SmsMessage.createFromPdu(pdu, format)?.status
      ?: return Telephony.Sms.STATUS_COMPLETE
    if (format == "3gpp2") {
      // CDMA: error class in bits 24-25 (0 ok, 2 temporary, 3 permanent); with class 0, code 2
      // in bits 16-23 means delivered.
      val errorClass = (raw shr 24) and 3
      val code = (raw shr 16) and 0xFF
      return when {
        errorClass == 3 -> Telephony.Sms.STATUS_FAILED
        errorClass == 0 && code == 2 -> Telephony.Sms.STATUS_COMPLETE
        else -> Telephony.Sms.STATUS_PENDING
      }
    }
    val status = raw
    // 3GPP TP-Status: 0x00-0x1F done, 0x20-0x3F still trying, 0x40 and up failed.
    return when {
      status >= 0x40 -> Telephony.Sms.STATUS_FAILED
      status >= 0x20 -> Telephony.Sms.STATUS_PENDING
      else -> Telephony.Sms.STATUS_COMPLETE
    }
  }
}
