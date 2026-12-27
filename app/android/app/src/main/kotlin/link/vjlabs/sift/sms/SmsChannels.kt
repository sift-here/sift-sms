package link.vjlabs.sift.sms

/**
 * Which channel an incoming SMS rings on. Plain values only, so it is unit-tested
 * without Android.
 */
object SmsChannels {
  const val MESSAGES = "messages"
  const val PROMOS = "promotions"
  const val OTP = "otp"
  const val FLASH = "flash"

  /**
   * A stated code always pops up (someone is waiting on a sign-in screen), even in a flash SMS;
   * any other flash SMS is quiet; then promotions; everything else rings.
   */
  fun forIncoming(statesCode: Boolean, flash: Boolean, promo: Boolean): String = when {
    statesCode -> OTP
    flash -> FLASH
    promo -> PROMOS
    else -> MESSAGES
  }
}
