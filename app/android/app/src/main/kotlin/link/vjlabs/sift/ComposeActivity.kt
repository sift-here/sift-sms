package link.vjlabs.sift

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.os.Bundle

/**
 * `sms:` / `smsto:` links from other apps ("send SMS" in Contacts, a tapped number).
 * Shows nothing: it relaunches Sift SMS as the launcher does, with a compose target carrying the
 * number and any text, and finishes.
 */
class ComposeActivity : Activity() {
  override fun onCreate(savedInstanceState: Bundle?) {
    super.onCreate(savedInstanceState)
    val to = intent.data?.encodedSchemeSpecificPart?.substringBefore('?')?.let(Uri::decode)
      ?.split(';', ',')?.firstOrNull()?.trim().orEmpty()
    val body = intent.getStringExtra("sms_body")
      ?: intent.getStringExtra(Intent.EXTRA_TEXT)
      ?: bodyParam(intent.data)
      ?: ""
    startActivity(
      Intent(Intent.ACTION_MAIN)
        .addCategory(Intent.CATEGORY_LAUNCHER)
        .setClass(this, MainActivity::class.java)
        .putExtra(MainActivity.EXTRA_TARGET, MainActivity.composeTarget(to, body))
        .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_RESET_TASK_IF_NEEDED),
    )
    finish()
  }

  /** `body=` from `sms:123?body=…&x=…`, decoded once; null when absent. */
  private fun bodyParam(uri: Uri?): String? {
    val query = uri?.encodedSchemeSpecificPart?.substringAfter('?', "") ?: return null
    return query.split('&')
      .firstOrNull { it.startsWith("body=") }
      ?.removePrefix("body=")
      ?.let(Uri::decode)
      ?.takeIf { it.isNotEmpty() }
  }
}
