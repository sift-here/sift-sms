package link.vjlabs.sift.sms

import android.app.Activity
import android.content.ClipData
import android.content.ClipDescription
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.PersistableBundle
import android.util.Log
import android.view.WindowManager
import android.widget.Toast

/**
 * The Copy button on a code SMS's notification. Some phones (HyperOS: `WRITE_CLIPBOARD: foreground`) let an
 * app write the clipboard only while it is in the foreground, so a copy from a background receiver is dropped
 * silently. This see-through screen copies while it is on screen, then closes at once; it never shows in recent
 * apps and brings no other Sift SMS screen forward (see the manifest).
 */
class CopyCodeActivity : Activity() {
  private var done = false
  private val handler = Handler(Looper.getMainLooper())
  private val fallback = Runnable { copyAndClose() }

  override fun onCreate(savedInstanceState: Bundle?) {
    super.onCreate(savedInstanceState)
    if (intent.getStringExtra(Notifier.EXTRA_CODE).isNullOrEmpty()) {
      finishQuietly()
      return
    }
    // A 1 px window that lets touches through and is never a keyboard target: it doesn't drive the status bar,
    // block the screen underneath or close that app's keyboard while it waits for focus.
    window.setLayout(1, 1)
    window.addFlags(
      WindowManager.LayoutParams.FLAG_NOT_TOUCH_MODAL or WindowManager.LayoutParams.FLAG_ALT_FOCUSABLE_IM,
    )
  }

  /**
   * Copied once the (see-through) window has focus: the app is then in the foreground and focused, whichever a
   * phone's clipboard checks (a write in onResume, before any window, could still be refused). If focus
   * never comes, it copies anyway after [FOCUS_WAIT_MS].
   */
  override fun onResume() {
    super.onResume()
    if (!done) handler.postDelayed(fallback, FOCUS_WAIT_MS)
  }

  override fun onWindowFocusChanged(hasFocus: Boolean) {
    super.onWindowFocusChanged(hasFocus)
    if (hasFocus) copyAndClose()
  }

  override fun onDestroy() {
    handler.removeCallbacks(fallback)
    super.onDestroy()
  }

  private fun copyAndClose() {
    if (done) return
    done = true
    handler.removeCallbacks(fallback)
    val code = intent.getStringExtra(Notifier.EXTRA_CODE)
    if (!code.isNullOrEmpty()) {
      val copied = copyCode(this, code)
      if (copied && !systemSaysCopied()) Toast.makeText(this, "Code copied", Toast.LENGTH_SHORT).show()
    }
    finishQuietly()
  }

  private fun finishQuietly() {
    finish()
    @Suppress("DEPRECATION")
    overridePendingTransition(0, 0)
  }

  companion object {
    /** How long to wait for window focus before copying anyway. */
    private const val FOCUS_WAIT_MS = 600L

    /**
     * Android 13+ shows its own "copied" note, so Sift SMS doesn't say it twice; Xiaomi's skin shows none (seen
     * on MIUI, Android 13), so there and below 13 Sift SMS says "Code copied".
     */
    fun systemSaysCopied(sdk: Int = Build.VERSION.SDK_INT, maker: String = Build.MANUFACTURER): Boolean =
      sdk >= 33 && maker.lowercase() !in setOf("xiaomi", "redmi", "poco")

    /** The intent the Copy button opens. */
    fun intent(context: Context, code: String): Intent =
      Intent(context, CopyCodeActivity::class.java)
        .putExtra(Notifier.EXTRA_CODE, code)
        .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_NO_ANIMATION)

    /**
     * Puts [code] on the clipboard, marked sensitive on Android 13+ (kept out of the clipboard preview). Shared with
     * the receiver's Copy, which already-posted notifications still use. False if Android refused (never the code in
     * the log).
     */
    fun copyCode(context: Context, code: String): Boolean = runCatching {
      val clip = ClipData.newPlainText("OTP", code)
      if (Build.VERSION.SDK_INT >= 33) {
        clip.description.extras = PersistableBundle().apply {
          putBoolean(ClipDescription.EXTRA_IS_SENSITIVE, true)
        }
      }
      context.getSystemService(ClipboardManager::class.java).setPrimaryClip(clip)
    }.onFailure { Log.w("SiftCopy", "copy failed: ${it.javaClass.simpleName}") }.isSuccess
  }
}
