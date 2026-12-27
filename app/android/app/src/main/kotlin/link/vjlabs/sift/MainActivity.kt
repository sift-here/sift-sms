package link.vjlabs.sift

import android.content.Intent
import io.flutter.embedding.engine.FlutterEngine
import link.vjlabs.sift.sms.SmsAppApi
import link.vjlabs.sift.sms.SmsAppHost
import link.vjlabs.sift.sms.SmsChangeApi
import link.vjlabs.sift.sms.SmsHostApi
import link.vjlabs.sift.sms.SmsObserver
import link.vjlabs.sift.sms.SmsReader

/**
 * Sift SMS. The SMS module on the engine; its targets are a message notification's
 * ([TARGET_SMS]) and an `sms:` link's new message ([TARGET_COMPOSE], from ComposeActivity).
 */
class MainActivity : SiftActivity() {
  private var smsReader: SmsReader? = null
  private var smsObserver: SmsObserver? = null
  private var smsApp: SmsAppHost? = null

  override fun configureModule(flutterEngine: FlutterEngine) {
    val messenger = flutterEngine.dartExecutor.binaryMessenger
    val reader = SmsReader(applicationContext.contentResolver)
    smsReader = reader
    SmsHostApi.setUp(messenger, reader)
    smsApp = SmsAppHost(this).also { SmsAppApi.setUp(messenger, it) }
    smsObserver = SmsObserver(applicationContext.contentResolver, SmsChangeApi(messenger))
      .also { it.start() }
  }

  override fun cleanUpModule(flutterEngine: FlutterEngine) {
    smsObserver?.stop()
    smsObserver = null
    SmsHostApi.setUp(flutterEngine.dartExecutor.binaryMessenger, null)
    SmsAppApi.setUp(flutterEngine.dartExecutor.binaryMessenger, null)
    smsApp?.dispose()
    smsApp = null
    smsReader?.dispose()
    smsReader = null
  }

  @Deprecated("FlutterActivity still routes results here")
  override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
    if (smsApp?.onActivityResult(requestCode) == true) return
    @Suppress("DEPRECATION")
    super.onActivityResult(requestCode, resultCode, data)
  }

  override fun targetOf(intent: Intent): String? {
    val target = intent.getStringExtra(EXTRA_TARGET) ?: return null
    return when {
      target == TARGET_SMS -> target
      // "compose:<number>:<text>" from ComposeActivity (both Uri-encoded).
      target.startsWith("$TARGET_COMPOSE:") -> target
      else -> null
    }
  }

  companion object {
    const val EXTRA_TARGET = SiftActivity.EXTRA_TARGET
    const val TARGET_SMS = "sms"
    const val TARGET_COMPOSE = "compose"

    fun composeTarget(to: String, body: String): String =
      "$TARGET_COMPOSE:${android.net.Uri.encode(to)}:${android.net.Uri.encode(body)}"
  }
}
