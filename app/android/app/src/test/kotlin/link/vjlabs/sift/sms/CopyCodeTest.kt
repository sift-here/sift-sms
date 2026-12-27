package link.vjlabs.sift.sms

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** When Sift SMS says "Code copied" itself (the phone shows no note of its own). */
class CopyCodeTest {
  @Test fun saysItBelowAndroid13() {
    assertFalse(CopyCodeActivity.systemSaysCopied(32, "Google"))
    assertFalse(CopyCodeActivity.systemSaysCopied(26, "samsung"))
  }

  @Test fun leavesItToAndroid13AndLater() {
    assertTrue(CopyCodeActivity.systemSaysCopied(33, "Google"))
    assertTrue(CopyCodeActivity.systemSaysCopied(36, "samsung"))
  }

  @Test fun saysItOnXiaomiPhonesWhichShowNoNote() {
    assertFalse(CopyCodeActivity.systemSaysCopied(33, "Xiaomi"))
    assertFalse(CopyCodeActivity.systemSaysCopied(36, "Redmi"))
    assertFalse(CopyCodeActivity.systemSaysCopied(34, "POCO"))
  }
}
