package link.vjlabs.sift.sms

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * [OtpCheck] against the cases the Dart side is held to
 * (`packages/sms_classifier/test/fixtures/stated_otp.tsv`), so the pop-up and the old-OTP clearing
 * never disagree on what a code is.
 */
class OtpCheckTest {
  private val name = "packages/sms_classifier/test/fixtures/stated_otp.tsv"

  private fun cases(): File {
    var d: File? = File(System.getProperty("user.dir")).absoluteFile
    while (d != null) {
      File(d, name).let { if (it.isFile) return it }
      d = d.parentFile
    }
    throw AssertionError("$name not found from ${System.getProperty("user.dir")}")
  }

  @Test fun readsEveryCaseAsTheDartSideDoes() {
    val rows = cases().readLines(Charsets.UTF_8).filter { it.isNotBlank() && !it.startsWith("#") }
    assertTrue(rows.size >= 20)
    for (row in rows) {
      // The body may hold a tab: only the first two split columns off.
      val (code, validMs, raw) = row.split("\t", limit = 3)
      val body = Regex("""\\(u[0-9A-Fa-f]{4}|n)""").replace(raw) { m ->
        val s = m.groupValues[1]
        Regex.escapeReplacement(if (s == "n") "\n" else s.drop(1).toInt(16).toChar().toString())
      }
      val stated = OtpCheck.statedOtp(body)
      assertEquals(raw, code, stated?.code ?: "-")
      assertEquals(raw, validMs, stated?.validForMs?.toString() ?: "-")
    }
  }
}
