package link.vjlabs.sift.sms

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Person
import android.app.RemoteInput
import android.content.BroadcastReceiver
import android.content.ContentUris
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.ContactsContract
import android.util.Log
import android.widget.RemoteViews
import link.vjlabs.sift.MainActivity
import link.vjlabs.sift.R

/**
 * Notifications for incoming SMS while Sift SMS is the SMS app: sender and text, an
 * OTP **Copy** button, **Reply** and **Mark read**. Promotions (`…-P` senders) arrive silently.
 * An SMS that states its code pops up with only the code, large, and the sender.
 * Posted from the receiver itself, so they work with Sift SMS closed. Uses only platform APIs.
 */
class Notifier(private val context: Context) {
  private val manager = context.getSystemService(NotificationManager::class.java)

  fun showIncoming(
    address: String,
    body: String,
    subId: Int?,
    row: Uri?,
    saved: Boolean,
    flash: Boolean = false,
  ) {
    ensureChannels()
    // Only an SMS that states its code gets the big-code pop-up.
    val stated = runCatching { OtpCheck.statedOtp(body) }.getOrNull()
    val promo = PROMO.matches(address)
    // A flash SMS is quiet unless it states a code.
    val channel = SmsChannels.forIncoming(statesCode = stated != null, flash = flash, promo = promo)
    // An OTP has its own id, so its timeout never removes a later SMS from that sender, and it
    // doesn't replace that sender's earlier notification. A quiet flash SMS has its
    // own too, so it never replaces an ordinary message from that sender you haven't seen.
    val id = notificationId(address).let {
      when (channel) {
        CH_OTP -> it xor OTP_BIT
        CH_FLASH -> it xor FLASH_BIT
        else -> it
      }
    }
    val contact = contact(address)
    val title = contact?.name ?: address.ifEmpty { "Unknown sender" }
    val shownTitle = if (saved) title else "Not saved: $title"
    val builder = Notification.Builder(context, channel)
      .setSmallIcon(R.drawable.ic_stat_sms)
      .setContentTitle(shownTitle)
      // An OTP's line in the shade's grouped view shows the code, not the whole text.
      .setContentText(stated?.code ?: body)
      .setCategory(Notification.CATEGORY_MESSAGE)
      .setAutoCancel(true)
      .setWhen(System.currentTimeMillis())
      .setShowWhen(true)
      .setContentIntent(openMessages(id))
    if (flash) builder.setSubText("Flash message")
    if (stated != null) {
      otpLayout(builder, stated, shownTitle, title, body)
    } else {
      chat(builder, address, shownTitle, contact?.uri, body)
    }

    // Copy only for a stated code — a guess would offer "Copy 1234" (an account
    // tail) on bank alerts.
    val code = stated?.code
    if (code != null) {
      builder.addAction(Notification.Action.Builder(null, "Copy $code", copyCode(id, code)).build())
    }
    val rowId = row?.let { ContentUris.parseId(it) } ?: -1L
    if (REPLYABLE.matches(address)) {
      val input = RemoteInput.Builder(KEY_REPLY).setLabel("Reply").build()
      builder.addAction(
        Notification.Action.Builder(
          null, "Reply",
          pending(id, ACTION_REPLY, mutable = true) {
            putExtra(EXTRA_ADDRESS, address)
            putExtra(EXTRA_ROW, rowId)
            if (subId != null) putExtra(EXTRA_SUB, subId)
          },
        )
          .addRemoteInput(input)
          // As a chat, the phone would add one-tap reply chips ("Yes") that send an SMS at
          // once; replying stays a typed reply.
          .setAllowGeneratedReplies(false)
          .build(),
      )
    }
    if (rowId >= 0) {
      builder.addAction(
        action(id, "Mark read", ACTION_READ) {
          putExtra(EXTRA_ROW, rowId)
          putExtra(EXTRA_ADDRESS, address)
        },
      )
    }
    manager.notify(id, builder.build())
  }

  /**
   * An SMS is a 1:1 chat from its sender, the way other SMS apps post it, so Android and
   * apps that read notifications treat it as a person talking. A saved contact carries its contacts link (how a saved person is told
   * from a stranger); a sender ID like AX-HDFCBK is its title, as before.
   */
  private fun chat(
    builder: Notification.Builder,
    address: String,
    sender: String,
    contactUri: Uri?,
    body: String,
  ) {
    val now = System.currentTimeMillis()
    if (Build.VERSION.SDK_INT < 28) {
      @Suppress("DEPRECATION")
      builder.setStyle(Notification.MessagingStyle("You").addMessage(body, now, sender))
      return
    }
    val person = Person.Builder()
      .setName(sender)
      .setKey(address)
      .apply { if (contactUri != null) setUri(contactUri.toString()) }
      .build()
    builder
      .setStyle(
        Notification.MessagingStyle(Person.Builder().setName("You").build())
          .addMessage(body, now, person),
      )
      .addPerson(person)
  }

  /**
   * The code large with the sender under it — in the pop-up and the collapsed row;
   * pulled open, the whole message too. Private, with "OTP from <sender>" as the lock-screen
   * form — Android uses that form only when the phone hides sensitive notification content;
   * an app can't force it (a channel's lock-screen setting is the user's).
   * Gone after the SMS's "valid for" time, else 10 minutes. Tapping still opens Messages;
   * Copy stays.
   */
  private fun otpLayout(
    builder: Notification.Builder,
    otp: OtpCheck.Stated,
    sender: String,
    plainName: String,
    body: String,
  ) {
    val pkg = context.packageName
    val small = RemoteViews(pkg, R.layout.notification_otp).apply {
      setTextViewText(R.id.otp_code, otp.code)
      setTextViewText(R.id.otp_sender, sender)
    }
    val big = RemoteViews(pkg, R.layout.notification_otp_big).apply {
      setTextViewText(R.id.otp_code, otp.code)
      setTextViewText(R.id.otp_sender, sender)
      setTextViewText(R.id.otp_body, body)
    }
    val public = Notification.Builder(context, CH_OTP)
      .setSmallIcon(R.drawable.ic_stat_sms)
      .setContentTitle("OTP from $plainName")
      .build()
    builder
      .setStyle(Notification.DecoratedCustomViewStyle())
      .setCustomContentView(small)
      // Same as the shade row. MIUI 13 cuts the sender line off its pop-up;
      // the large code matters more.
      .setCustomHeadsUpContentView(small)
      .setCustomBigContentView(big)
      .setVisibility(Notification.VISIBILITY_PRIVATE)
      .setPublicVersion(public)
      .setTimeoutAfter(otp.validForMs?.takeIf { it > 0 } ?: OTP_TIMEOUT_MS)
      // The whole SMS in the extras too (the custom views hold it only as pixels), so an
      // app that reads notifications sees a code, not a bare number. Never shown: the views draw the row.
      .addExtras(android.os.Bundle().apply { putCharSequence(Notification.EXTRA_BIG_TEXT, body) })
  }

  /**
   * "Not sent to Aarti" — a reply from a notification or a quick reply failed.
   * [endsReply]: failed at once, so it takes the sender's notification id and ends the spinner
   * Android shows on a reply typed into it. A failure the radio reports later gets its own id,
   * so it neither replaces nor is replaced by a newer message from that person. Tapping opens
   * Messages, where the chat shows Retry.
   */
  fun showNotSent(address: String, endsReply: Boolean) {
    ensureChannels()
    val id = notificationId(address).let { if (endsReply) it else it xor NOT_SENT_BIT }
    val title = contactName(address) ?: address.ifEmpty { "Unknown number" }
    manager.notify(
      id,
      Notification.Builder(context, CH_MESSAGES)
        .setSmallIcon(R.drawable.ic_stat_sms)
        .setContentTitle("Not sent to $title")
        .setContentText("Open Sift SMS to try again.")
        .setCategory(Notification.CATEGORY_ERROR)
        .setAutoCancel(true)
        .setContentIntent(openMessages(id))
        .build(),
    )
  }

  fun showMmsNotice() {
    ensureChannels()
    manager.notify(
      MMS_ID,
      Notification.Builder(context, CH_MESSAGES)
        .setSmallIcon(R.drawable.ic_stat_sms)
        .setContentTitle(MMS_TITLE)
        .setContentText(MMS_TEXT)
        // The second sentence is what to do; one line would cut it off.
        .setStyle(Notification.BigTextStyle().bigText(MMS_TEXT))
        .setAutoCancel(true)
        .build(),
    )
  }

  fun cancel(id: Int) = manager.cancel(id)

  /**
   * After a reply typed into the notification. Android 15+ marks a
   * replied notification "lifetime extended by direct reply": the app's cancel and a timeout can't
   * remove it, and once the app has cancelled, its updates are dropped (AOSP
   * NotificationManagerService; seen on Android 16). An **update** clears the
   * mark — so: post an update showing the reply, wait a moment, then cancel. [done] runs when
   * finished, so the receiver can stay alive that long.
   */
  fun endReply(id: Int, reply: String, done: () -> Unit) {
    if (Build.VERSION.SDK_INT < 35) {
      runCatching { manager.cancel(id) }
      done()
      return
    }
    val updated = runCatching {
      val current = manager.activeNotifications.firstOrNull { it.id == id }?.notification
        ?: return@runCatching false
      manager.notify(
        id,
        Notification.Builder.recoverBuilder(context, current)
          .setRemoteInputHistory(arrayOf<CharSequence>(reply))
          .setOnlyAlertOnce(true)
          .addExtras(android.os.Bundle().apply { putBoolean(EXTRA_REPLIED, true) })
          .build(),
      )
      true
    }.getOrElse {
      Log.w("SiftNotifyAction", "endReply update failed: ${it.javaClass.simpleName}") // never the text
      false
    }
    // The update must be applied before the cancel, or the cancel wins and the update is dropped.
    android.os.Handler(android.os.Looper.getMainLooper()).postDelayed(
      {
        // Only the notification that shows the reply: a new SMS from that sender inside the wait
        // reuses the id and must stay.
        runCatching {
          val still = manager.activeNotifications.firstOrNull { it.id == id }?.notification
          if (still == null || still.extras.getBoolean(EXTRA_REPLIED)) manager.cancel(id)
        }
        done()
      },
      if (updated) REPLIED_CANCEL_DELAY_MS else 0L,
    )
  }

  /** Also run when the app asks what rings, so its words match Android's page. */
  fun ensureChannels() {
    // Each on its own: a phone that already has Messages still gets OTPs.
    if (manager.getNotificationChannel(CH_MESSAGES) == null) {
      manager.createNotificationChannel(
        NotificationChannel(CH_MESSAGES, "Messages", NotificationManager.IMPORTANCE_HIGH),
      )
    }
    // This one and OTPs are asked for again under their old names, "Promotions" and "One-time
    // codes": Android then changes only the name, never the sound or what you set.
    if (manager.getNotificationChannel(CH_PROMOS)?.name != "Offers") {
      manager.createNotificationChannel(
        NotificationChannel(CH_PROMOS, "Offers", NotificationManager.IMPORTANCE_LOW).apply {
          setSound(null, null)
          enableVibration(false)
        },
      )
    }
    if (manager.getNotificationChannel(CH_FLASH) == null) {
      // In the shade, no sound, no vibration, no pop-up.
      manager.createNotificationChannel(
        NotificationChannel(CH_FLASH, "Flash messages", NotificationManager.IMPORTANCE_LOW).apply {
          description = "Messages a sender flashes on screen. Sift SMS keeps them without a sound."
          setSound(null, null)
          enableVibration(false)
        },
      )
    }
    if (manager.getNotificationChannel(CH_OTP)?.name != "OTPs") {
      manager.createNotificationChannel(
        NotificationChannel(CH_OTP, "OTPs", NotificationManager.IMPORTANCE_HIGH).apply {
          description = "The code large, the sender under it"
        },
      )
    }
  }

  /** A saved contact: its name and, for the chat's sender, its contacts link. */
  private class Contact(val name: String, val uri: Uri?)

  private fun contact(address: String): Contact? = runCatching {
    if (address.isBlank()) return null
    val uri = Uri.withAppendedPath(ContactsContract.PhoneLookup.CONTENT_FILTER_URI, Uri.encode(address))
    context.contentResolver.query(
      uri,
      arrayOf(
        ContactsContract.PhoneLookup.DISPLAY_NAME,
        ContactsContract.PhoneLookup._ID,
        ContactsContract.PhoneLookup.LOOKUP_KEY,
      ),
      null, null, null,
    )?.use {
      if (!it.moveToFirst()) return@use null
      val name = it.getString(0) ?: return@use null
      val link = runCatching { ContactsContract.Contacts.getLookupUri(it.getLong(1), it.getString(2)) }.getOrNull()
      Contact(name, link)
    }
  }.getOrNull()

  private fun contactName(address: String): String? = contact(address)?.name

  private fun openMessages(id: Int): PendingIntent = PendingIntent.getActivity(
    context, id,
    Intent(Intent.ACTION_MAIN)
      .addCategory(Intent.CATEGORY_LAUNCHER)
      .setClass(context, MainActivity::class.java)
      .putExtra(MainActivity.EXTRA_TARGET, MainActivity.TARGET_SMS)
      .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_RESET_TASK_IF_NEEDED),
    PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
  )

  /**
   * Copy opens a see-through screen that copies while it is on screen: some phones (HyperOS) drop a
   * clipboard write from the background, which a broadcast to the receiver is. The shade closes, as it does for any
   * button that opens a screen.
   */
  private fun copyCode(id: Int, code: String): PendingIntent = PendingIntent.getActivity(
    context, id, CopyCodeActivity.intent(context, code),
    PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
  )

  private fun action(id: Int, label: String, act: String, extras: Intent.() -> Unit) =
    Notification.Action.Builder(null, label, pending(id, act, mutable = false, extras)).build()

  private fun pending(id: Int, act: String, mutable: Boolean, extras: Intent.() -> Unit): PendingIntent {
    val intent = Intent(context, NotificationActionReceiver::class.java)
      .setAction(act)
      .putExtra(EXTRA_NOTIFICATION, id)
      .apply(extras)
    val flags = PendingIntent.FLAG_UPDATE_CURRENT or
      (if (mutable) PendingIntent.FLAG_MUTABLE else PendingIntent.FLAG_IMMUTABLE)
    return PendingIntent.getBroadcast(context, id * 8 + act.hashCode() % 8, intent, flags)
  }

  companion object {
    const val CH_MESSAGES = SmsChannels.MESSAGES
    const val CH_PROMOS = SmsChannels.PROMOS
    const val CH_OTP = SmsChannels.OTP
    const val CH_FLASH = SmsChannels.FLASH

    /** An OTP pop-up that doesn't say how long it is valid goes after this. */
    private const val OTP_TIMEOUT_MS = 10 * 60 * 1000L
    const val ACTION_COPY = "link.vjlabs.sift.COPY"
    const val ACTION_REPLY = "link.vjlabs.sift.REPLY"
    const val ACTION_READ = "link.vjlabs.sift.READ"
    const val EXTRA_NOTIFICATION = "notification"
    const val EXTRA_CODE = "code"
    const val EXTRA_ADDRESS = "address"
    const val EXTRA_ROW = "row"
    const val EXTRA_SUB = "sub"
    const val KEY_REPLY = "reply"
    private const val MMS_ID = 1

    /**
     * The picture-message notice. MmsReceiver neither downloads nor stores the MMS, so
     * no other SMS app gets it later either. Sift SMS doesn't read the MMS, so it can't name the sender.
     */
    const val MMS_TITLE = "A picture message (MMS) came"
    const val MMS_TEXT = "Sift SMS cannot show these yet. Ask the sender to send it on WhatsApp."
    private const val NOT_SENT_BIT = 0x40000000
    private const val OTP_BIT = 0x20000000
    private const val FLASH_BIT = 0x10000000

    /** After a reply: the wait between the update and the cancel. */
    private const val REPLIED_CANCEL_DELAY_MS = 800L

    /** Marks the update that shows a reply. */
    private const val EXTRA_REPLIED = "link.vjlabs.sift.REPLIED"

    /** TRAI promotional header: two letters, sender, `-P`. */
    private val PROMO = Regex("^[A-Z]{2}-[A-Za-z0-9]{2,9}-P$", RegexOption.IGNORE_CASE)

    /** A phone number can be replied to; a business header (AX-HDFCBK-T) can't. */
    private val REPLYABLE = Regex("^\\+?[0-9][0-9 ()-]{4,}$")

    /** One notification per sender (a new SMS replaces that sender's last one). */
    fun notificationId(address: String): Int = (address.hashCode() and 0x3fffffff) + 16
  }
}

/** Copy / Reply / Mark read from a notification (not exported). */
class NotificationActionReceiver : BroadcastReceiver() {
  override fun onReceive(context: Context, intent: Intent) {
    val id = intent.getIntExtra(Notifier.EXTRA_NOTIFICATION, 0)
    val notifier = Notifier(context)
    val store = SmsStore(context.contentResolver)
    val row = intent.getLongExtra(Notifier.EXTRA_ROW, -1L)
    try {
      when (intent.action) {
        Notifier.ACTION_COPY -> {
          // New notifications copy through CopyCodeActivity; ones already in the shade from an older build
          // still come here (it works where a phone allows clipboard writes from the background).
          val code = intent.getStringExtra(Notifier.EXTRA_CODE) ?: return
          CopyCodeActivity.copyCode(context, code)
        }
        Notifier.ACTION_READ -> {
          // Every unread SMS from that sender, not only the one shown.
          val address = intent.getStringExtra(Notifier.EXTRA_ADDRESS)
          if (row >= 0) store.markRead(listOf(row))
          if (!address.isNullOrEmpty()) store.markReadFrom(address)
          notifier.cancel(id)
        }
        Notifier.ACTION_REPLY -> {
          val text = RemoteInput.getResultsFromIntent(intent)
            ?.getCharSequence(Notifier.KEY_REPLY)?.toString()?.trim()
          val address = intent.getStringExtra(Notifier.EXTRA_ADDRESS)
          if (text.isNullOrEmpty() || address.isNullOrEmpty()) return
          val sub = if (intent.hasExtra(Notifier.EXTRA_SUB)) intent.getIntExtra(Notifier.EXTRA_SUB, -1) else null
          try {
            SmsSender.send(context, address, text, sub, notifyIfFailed = true)
          } catch (e: Exception) {
            // Before the radio was even asked: say so instead of leaving the reply spinning.
            Log.e("SiftNotifyAction", "reply failed", e) // never the text
            runCatching { notifier.showNotSent(address, endsReply = true) }
            return
          }
          if (row >= 0) store.markRead(listOf(row))
          // Stays alive until the update-then-cancel is done (well inside a receiver's ~10 s).
          val pending = goAsync()
          try {
            notifier.endReply(id, text) { pending.finish() }
          } catch (e: Exception) {
            pending.finish() // never hold the broadcast
            throw e
          }
        }
      }
    } catch (e: Exception) {
      Log.e("SiftNotifyAction", "action failed", e) // never the text
    }
  }
}
