package link.vjlabs.sift.sms

import android.app.Activity
import android.app.NotificationManager
import android.app.role.RoleManager
import android.content.ActivityNotFoundException
import android.content.Intent
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.provider.Telephony
import android.telephony.SubscriptionManager
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors

/**
 * Dart's side of being the SMS app: the role prompt, SIMs, sending, marking
 * read. Store writes run on one background thread; replies return on the main looper.
 */
class SmsAppHost(private val activity: Activity) : SmsAppApi {
  private val context = activity.applicationContext
  private val worker: ExecutorService = Executors.newSingleThreadExecutor()
  private val main = Handler(Looper.getMainLooper())
  private var pendingRole: ((Result<Boolean>) -> Unit)? = null

  init {
    // A send whose answer never came back (Sift SMS killed right after Send) would say
    // "Sending" for good; at start, ones older than 10 minutes become "not sent" with Retry.
    worker.execute {
      runCatching {
        // Once per process: a second engine (a duplicate MainActivity) doesn't sweep again.
        if (swept.compareAndSet(false, true) && isDefaultSmsApp()) {
          SmsStore(context.contentResolver)
            .failStuckOutgoing(System.currentTimeMillis() - STUCK_SENDING_MS)
        }
      }
    }
  }

  override fun isDefaultSmsApp(): Boolean =
    if (Build.VERSION.SDK_INT >= 29) {
      context.getSystemService(RoleManager::class.java)?.isRoleHeld(RoleManager.ROLE_SMS) == true
    } else {
      Telephony.Sms.getDefaultSmsPackage(context) == context.packageName
    }

  override fun requestDefaultSmsApp(callback: (Result<Boolean>) -> Unit) {
    if (isDefaultSmsApp()) return callback(Result.success(true))
    pendingRole?.invoke(Result.success(false)) // an older prompt never answered
    pendingRole = callback
    val intent = if (Build.VERSION.SDK_INT >= 29) {
      context.getSystemService(RoleManager::class.java).createRequestRoleIntent(RoleManager.ROLE_SMS)
    } else {
      @Suppress("DEPRECATION")
      Intent(Telephony.Sms.Intents.ACTION_CHANGE_DEFAULT)
        .putExtra(Telephony.Sms.Intents.EXTRA_PACKAGE_NAME, context.packageName)
    }
    try {
      activity.startActivityForResult(intent, REQUEST_ROLE)
    } catch (e: Exception) {
      pendingRole = null
      callback(Result.failure(e))
    }
  }

  /** The dialer with the number filled in; nothing is dialled, no permission. */
  override fun openDialer(number: String) {
    activity.startActivity(Intent(Intent.ACTION_DIAL, android.net.Uri.fromParts("tel", number, null)))
  }

  /** Android's own add-contact screen with the number filled in. */
  override fun addContact(number: String) {
    activity.startActivity(
      Intent(Intent.ACTION_INSERT_OR_EDIT)
        .setType(android.provider.ContactsContract.Contacts.CONTENT_ITEM_TYPE)
        .putExtra(android.provider.ContactsContract.Intents.Insert.PHONE, number),
    )
  }

  /** From MainActivity.onActivityResult; true when it was ours. */
  fun onActivityResult(requestCode: Int): Boolean {
    if (requestCode != REQUEST_ROLE) return false
    val callback = pendingRole ?: return true
    pendingRole = null
    callback(Result.success(isDefaultSmsApp()))
    return true
  }

  override fun openDefaultAppsSettings() {
    activity.startActivity(
      Intent(Settings.ACTION_MANAGE_DEFAULT_APPS_SETTINGS).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
    )
  }

  /**
   * Can a new message ring? The app-wide switch, and the Messages and OTPs channels.
   * They are made, or given their new names, first, so Android's page has the names the
   * app says; one that is missing all the same counts as on. Offers and Flash are quiet by design.
   */
  override fun notificationState(): SmsNotifState {
    runCatching { Notifier(context).ensureChannels() }
    val manager = context.getSystemService(NotificationManager::class.java)
    fun on(id: String) = manager.getNotificationChannel(id)?.importance != NotificationManager.IMPORTANCE_NONE
    return SmsNotifState(
      appAllowed = manager.areNotificationsEnabled(),
      messagesOn = on(SmsChannels.MESSAGES),
      codesOn = on(SmsChannels.OTP),
      // Before 13 there is no notification dialog: only Settings turns them on.
      canAsk = Build.VERSION.SDK_INT >= 33,
    )
  }

  /**
   * Android's page for one channel, or for Sift SMS's notifications while the channel
   * doesn't exist yet. A phone without the channel page (some makers) gets the next page down.
   */
  override fun openChannelSettings(channelId: String) {
    val manager = context.getSystemService(NotificationManager::class.java)
    if (manager.getNotificationChannel(channelId) == null) return openNotificationSettings()
    try {
      start(
        Intent(Settings.ACTION_CHANNEL_NOTIFICATION_SETTINGS)
          .putExtra(Settings.EXTRA_APP_PACKAGE, context.packageName)
          .putExtra(Settings.EXTRA_CHANNEL_ID, channelId),
      )
    } catch (e: ActivityNotFoundException) {
      openNotificationSettings()
    }
  }

  /**
   * Android's page for all of Sift SMS's notifications; App info where a phone has no such
   * page. A failure there goes back to Dart, which says "Couldn't open that setting".
   */
  override fun openNotificationSettings() {
    try {
      start(
        Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
          .putExtra(Settings.EXTRA_APP_PACKAGE, context.packageName),
      )
    } catch (e: ActivityNotFoundException) {
      start(
        Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS)
          .setData(android.net.Uri.fromParts("package", context.packageName, null)),
      )
    }
  }

  private fun start(intent: Intent) =
    activity.startActivity(intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))

  override fun listSims(): List<SimCard> = try {
    context.getSystemService(SubscriptionManager::class.java)
      ?.activeSubscriptionInfoList.orEmpty()
      .sortedBy { it.simSlotIndex }
      .map {
        SimCard(
          subId = it.subscriptionId.toLong(),
          slot = it.simSlotIndex.toLong(),
          label = (it.displayName ?: it.carrierName)?.toString()?.takeIf(String::isNotBlank)
            ?: "SIM ${it.simSlotIndex + 1}",
        )
      }
  } catch (e: SecurityException) {
    emptyList() // no READ_PHONE_STATE yet
  }

  override fun buildNumber(): Long {
    val info = context.packageManager.getPackageInfo(context.packageName, 0)
    @Suppress("DEPRECATION") // below Android 9 the only one
    return if (Build.VERSION.SDK_INT >= 28) info.longVersionCode else info.versionCode.toLong()
  }

  override fun defaultSmsSubId(): Long? =
    SubscriptionManager.getDefaultSmsSubscriptionId().takeIf { it >= 0 }?.toLong()

  override fun sendSms(address: String, body: String, subId: Long?, callback: (Result<Long>) -> Unit) =
    run(callback) {
      check(isDefaultSmsApp()) { "Sift SMS isn't the SMS app" }
      SmsSender.send(context, address, body, subId?.toInt())
    }

  override fun resendSms(id: Long, callback: (Result<Unit>) -> Unit) =
    run(callback) {
      // Another app holds the role since the chat was opened: Android would send it but refuse the
      // row's new date, and the chat would wait for that for ever.
      check(isDefaultSmsApp()) { "Sift SMS isn't the SMS app" }
      SmsSender.resend(context, id)
    }

  override fun markRead(ids: List<Long>, callback: (Result<Long>) -> Unit) = run(callback) {
    if (!isDefaultSmsApp()) 0L else SmsStore(context.contentResolver).markRead(ids).toLong()
  }

  override fun deleteMessages(refs: List<MessageRef>, callback: (Result<Long>) -> Unit) =
    run(callback) {
      if (!isDefaultSmsApp()) return@run 0L
      val pairs = refs.map { it.id to it.date }
      val gone = SmsStore(context.contentResolver).delete(pairs)
      runCatching { DeliveryLog.of(context).forget(pairs) }
      runCatching { FlashLog.of(context).forget(pairs) }
      gone.toLong()
    }

  override fun deliveryStates(ids: List<Long>, callback: (Result<List<DeliveryState>>) -> Unit) =
    run(callback) { DeliveryLog.of(context).states(ids) }

  override fun flashMessages(callback: (Result<List<MessageRef>>) -> Unit) =
    run(callback) { FlashLog.of(context).all() }

  override fun restoreLogs(delivery: List<DeliveryState>, flash: List<MessageRef>, callback: (Result<Unit>) -> Unit) =
    run(callback) {
      // One transaction each: thousands of rows, and none of them alone.
      DeliveryLog.of(context).restore(delivery)
      FlashLog.of(context).restore(flash.map { it.id to it.date })
    }

  fun dispose() {
    pendingRole = null
    worker.shutdown()
  }

  private fun <T> run(callback: (Result<T>) -> Unit, work: () -> T) {
    worker.execute {
      val result = runCatching(work)
      main.post { callback(result) }
    }
  }

  private companion object {
    const val REQUEST_ROLE = 4214
    const val STUCK_SENDING_MS = 10 * 60 * 1000L
    val swept = java.util.concurrent.atomic.AtomicBoolean(false)
  }
}
