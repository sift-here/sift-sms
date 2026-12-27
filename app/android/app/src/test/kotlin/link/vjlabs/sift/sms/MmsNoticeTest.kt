package link.vjlabs.sift.sms

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Test

/** The picture-message notice's words. */
class MmsNoticeTest {
  @Test fun saysWhatCameAndWhatToDo() {
    assertEquals("A picture message (MMS) came", Notifier.MMS_TITLE)
    assertEquals(
      "Sift SMS cannot show these yet. Ask the sender to send it on WhatsApp.",
      Notifier.MMS_TEXT,
    )
  }

  /** Sift SMS doesn't store the MMS, so no other SMS app shows it later. */
  @Test fun neverSendsYouToAnotherSmsApp() {
    assertFalse(Notifier.MMS_TEXT.contains("SMS app"))
  }
}
