package link.vjlabs.sift.sms

import org.junit.Assert.assertEquals
import org.junit.Test

class SmsChannelsTest {
  @Test fun flashIsQuiet() =
    assertEquals(SmsChannels.FLASH, SmsChannels.forIncoming(statesCode = false, flash = true, promo = false))

  @Test fun flashPromoIsStillFlash() =
    assertEquals(SmsChannels.FLASH, SmsChannels.forIncoming(statesCode = false, flash = true, promo = true))

  @Test fun flashWithACodeKeepsTheCodePopUp() =
    assertEquals(SmsChannels.OTP, SmsChannels.forIncoming(statesCode = true, flash = true, promo = false))

  @Test fun ordinarySmsUnchanged() {
    assertEquals(SmsChannels.MESSAGES, SmsChannels.forIncoming(statesCode = false, flash = false, promo = false))
    assertEquals(SmsChannels.PROMOS, SmsChannels.forIncoming(statesCode = false, flash = false, promo = true))
    assertEquals(SmsChannels.OTP, SmsChannels.forIncoming(statesCode = true, flash = false, promo = true))
  }
}
