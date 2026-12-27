package link.vjlabs.sift.sms

import android.content.ContentResolver
import android.database.ContentObserver
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.provider.Telephony

/**
 * Tells Dart when the SMS store changes: a new SMS arrives, the stock app marks one
 * read, deletes one, sends one. Bursts (a multi-part SMS, a thread delete) are folded into one
 * event 500 ms after the last change. Lives only while the app's process is alive.
 */
class SmsObserver(
  private val resolver: ContentResolver,
  private val changes: SmsChangeApi,
) {
  private val main = Handler(Looper.getMainLooper())
  private val fire = Runnable { changes.onSmsChanged { /* Dart may be gone; nothing to do */ } }

  private val observer = object : ContentObserver(main) {
    override fun onChange(selfChange: Boolean, uri: Uri?) {
      main.removeCallbacks(fire)
      main.postDelayed(fire, DEBOUNCE_MS)
    }
  }

  fun start() {
    // Registering needs no permission; reads still do.
    resolver.registerContentObserver(Telephony.Sms.CONTENT_URI, true, observer)
  }

  fun stop() {
    main.removeCallbacks(fire)
    resolver.unregisterContentObserver(observer)
  }

  private companion object {
    const val DEBOUNCE_MS = 500L
  }
}
