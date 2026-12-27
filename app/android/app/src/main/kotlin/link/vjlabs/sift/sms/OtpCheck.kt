package link.vjlabs.sift.sms

/**
 * The one-time code an SMS **states** — "OTP is 1234", "1234 is your OTP" — for the big-code
 * pop-up. A port of the Dart classifier's `extractOtp` + `isStatedOtp`
 * (`packages/sms_classifier/lib/src/otp.dart`), so the pop-up and Sift SMS's old-OTP clearing agree
 * on what an OTP is. Checked against the same cases as the Dart tests
 * (`packages/sms_classifier/test/fixtures/stated_otp.tsv`, by `OtpCheckTest`).
 *
 * Patterns are written as in Dart; [rx] turns `\s \w \W \d \D \b` into the ASCII / JavaScript
 * meanings Dart uses, so the phone's regex engine (ICU on Android) reads them the same way.
 * Pure Kotlin, no Android imports.
 */
object OtpCheck {
  data class Stated(val code: String, val validForMs: Long?)

  /** The stated code and its "valid for" time, or null when the SMS states none. */
  fun statedOtp(body: String): Stated? {
    // As the Dart classifier reads it: only the first 2000 characters, so a crafted 30 KB SMS
    // stays cheap inside the receiver (unbounded, 30 KB took ~30 s on the JIT).
    val read = if (body.length > MAX_BODY) body.substring(0, MAX_BODY) else body
    val code = extractOtp(read) ?: return null
    if (!isStatedOtp(body, code)) return null
    return Stated(code, validityMs(read))
  }

  /** `maxBodyChars` in classifier.dart. */
  const val MAX_BODY = 2000

  // ---- Dart regex meanings ------------------------------------------------------------------

  /** JavaScript's `\s` (Dart's RegExp is JavaScript's). */
  private const val WS = "\\t\\n\\u000B\\f\\r \\u00A0\\u1680\\u2000-\\u200A\\u2028\\u2029\\u202F\\u205F\\u3000\\uFEFF"
  private const val WORD = "A-Za-z0-9_"
  private const val B = "(?:(?<=[$WORD])(?![$WORD])|(?<![$WORD])(?=[$WORD]))"

  private fun rx(pattern: String, ignoreCase: Boolean = false): Regex {
    val out = StringBuilder()
    var inClass = false
    var i = 0
    while (i < pattern.length) {
      val c = pattern[i]
      if (c == '\\' && i + 1 < pattern.length) {
        val n = pattern[i + 1]
        out.append(
          when {
            n == 's' -> if (inClass) WS else "[$WS]"
            n == 'w' -> if (inClass) WORD else "[$WORD]"
            n == 'd' -> if (inClass) "0-9" else "[0-9]"
            n == 'W' && !inClass -> "[^$WORD]"
            n == 'D' && !inClass -> "[^0-9]"
            n == 'b' && !inClass -> B
            // Not translated: would get ICU's Unicode meaning, unlike Dart.
            n == 'S' || n == 'B' || (inClass && (n == 'W' || n == 'D' || n == 'b')) ->
              throw IllegalArgumentException("rx: \\$n is not translated in $pattern")
            else -> "\\$n"
          },
        )
        i += 2
        continue
      }
      if (c == '[' && !inClass) {
        inClass = true
        out.append(c)
        // A ']' right after '[' or '[^' would be a literal; none of ours do that.
      } else if (c == ']' && inClass) {
        inClass = false
        out.append(c)
      } else {
        out.append(c)
      }
      i++
    }
    return if (ignoreCase) Regex(out.toString(), RegexOption.IGNORE_CASE) else Regex(out.toString())
  }

  // ---- Patterns (same as otp.dart; `$` written as `\z`) ------------------------------------

  private val KEYWORD = rx(
    "\\b(?:otp|one[\\s-]?time[\\s-]?pass(?:word|code)?" +
      "|(?:verification|security|login|auth(?:entication)?|confirmation|sms|text)" +
      "\\s+code" +
      "|passcode|code\\s+is|pin\\s+is" +
      "|your\\s+(?:[\\w-]+\\s+){0,2}code" +
      "|is\\s+your\\s+(?:[\\w-]+\\s+){0,3}(?:code|otp|pin))\\b" +
      "|\\bcode\\s*:" +
      "|ओटीपी|सत्यापन\\s*कोड|वन\\s*टाइम\\s*पासवर्ड" +
      "|<#>",
    ignoreCase = true,
  )

  private val NOT_AN_OTP_CODE = rx(
    "(?:coupon|promo|discount|referral|voucher|gift|pin|postal|zip)\\s+code",
    ignoreCase = true,
  )

  private val NEGATED_BEFORE = rx(
    "(?:never|not|n't|ask(?:s|ed)?\\s+for)\\W+(?:\\w+\\W+){0,2}\\z",
    ignoreCase = true,
  )
  private val NEGATED_AFTER = rx(
    "^\\W*(?:never|not\\b|is\\s+not|will\\s+never|with\\s+anyone)",
    ignoreCase = true,
  )

  private val CANDIDATE = rx("(?<!\\d)(?:\\d{3}-\\d{3}|\\d{4,8})(?!\\d)")

  private val NOT_A_CODE_BEFORE = rx(
    "(?:\\brs\\.?|\\binr|₹|\\ba/?c(?:\\s*no\\.?)?|\\bacct|(?:^|[^a-z])x+|\\*+" +
      "|\\bending(?:\\s+with)?|\\bcard|\\bref(?:\\s*no\\.?)?|\\btxn\\s*id|\\bno|\\bid" +
      "|\\bamount|\\bamt|\\b(?:payment|txn|transaction)\\s+of" +
      "|\\border\\s*(?:id|no)?|\\bshipment|\\bawb|\\bpolicy|\\bpnr|\\bmerchant" +
      "|\\bconsumer\\s*no|\\bflat" +
      "|\\bcall(?:\\s+us)?(?:\\s+(?:on|at))?|\\bdial|\\bsms\\s+block(?:\\s+\\w+)?" +
      "|\\bsms\\s+\\w+\\s+to" +
      "|\\bblock(?:\\s+cc)?|\\bhelpline|\\btoll\\s*free|\\breport\\w*(?:\\s+\\w+)?\\s+(?:at|on)" +
      "|\\b(?:jan(?:uary)?|feb(?:ruary)?|mar(?:ch)?|apr(?:il)?|may|june?|july?" +
      "|aug(?:ust)?|sept?(?:ember)?|oct(?:ober)?|nov(?:ember)?|dec(?:ember)?))\\z",
  )

  private val STRONG_AFTER = rx(
    "^(?:[\\s:=#-]*(?:is)?[\\s:=#-]*|[^.\\n]{0,60}?\\bis\\s*:?\\s*)\\z",
    ignoreCase = true,
  )
  private val STRONG_BEFORE = rx("^\\s*(?:is|as)?\\b", ignoreCase = true)
  private val SENTENCE_BREAK = rx("[.!?]\\s|\\n")

  private val VALIDITY = rx(
    "(?:valid|expires?|expiring)\\D{0,20}?(\\d{1,3})\\s*" +
      "(min(?:ute)?s?|hrs?|hours?|sec(?:ond)?s?)\\b",
    ignoreCase = true,
  )

  private const val MAX_DISTANCE = 80

  private val STATED_BEFORE = rx(
    "^\\s*(?:is|as)\\s+(?:your|the|an?)?\\s*(?:[\\w-]+\\s+){0,3}\\z",
    ignoreCase = true,
  )
  private val STATED_AFTER = rx(
    "^(?:[\\s:=#-]*(?:is)?[\\s:=#-]*|(?:[^.\\n]|\\.(?=\\d))*?\\bis\\s*:?\\s*)\\z",
    ignoreCase = true,
  )
  private val MONEY_WORDS = rx(
    "\\b(?:avl|bal|balance|limit|due|amount|amt|total|ref|spent|debited|credited)\\b",
    ignoreCase = true,
  )
  private val STARTS_STATED = rx("^(?:is|as)\\b", ignoreCase = true)
  private const val MAX_CHECKED = 2000

  private val STRONG_WORDING = rx(
    "\\b(?:otp|one[\\s-]?time|verification|passcode)\\b|<#>|ओटीपी" +
      "|वन\\s*टाइम\\s*पासवर्ड|सत्यापन\\s*कोड",
    ignoreCase = true,
  )

  private val SPACED_GROUP_BEFORE = rx("\\d{3,}[ ]\\z")
  private val SPACED_GROUP_AFTER = rx("^[ ]\\d{3,}")
  private val TIME_AFTER = rx("^\\s?(?:hrs?|hours|am|pm)\\b", ignoreCase = true)
  private val YEAR = rx("^(?:19|20)\\d\\d\\z")
  private val YEAR_LEAD = rx("\\b(?:till|until|upto|up\\s+to|on|by|since|in|year|fy)\\z")
  private val TRAILING_PUNCT = rx("[\\s:#.=-]+\\z")

  // ---- extractOtp -------------------------------------------------------------------------

  private class Keyword(val start: Int, val end: Int, val negated: Boolean, val strong: Boolean)

  /** The best-guess code, as the Dart classifier stores it; null when there is none. */
  fun extractOtp(body: String): String? {
    val keywords = ArrayList<Keyword>()
    for (k in KEYWORD.findAll(body)) {
      val start = k.range.first
      val end = k.range.last + 1
      val from = if (start > 16) start - 16 else 0
      if (NOT_AN_OTP_CODE.containsMatchIn(body.substring(from, end))) continue
      val negated = NEGATED_BEFORE.containsMatchIn(body.substring(from, start)) ||
        NEGATED_AFTER.containsMatchIn(body.substring(end))
      keywords.add(Keyword(start, end, negated, STRONG_WORDING.containsMatchIn(k.value)))
    }
    if (keywords.isEmpty()) return null

    var best: String? = null
    var bestScore = Double.POSITIVE_INFINITY
    for (m in CANDIDATE.findAll(body)) {
      val mStart = m.range.first
      val mEnd = m.range.last + 1
      if (!looksLikeCode(body, mStart, mEnd)) continue
      for (k in keywords) {
        val after = mStart >= k.end
        val before = mEnd <= k.start
        val gap = when {
          after -> body.substring(k.end, mStart)
          before -> body.substring(mEnd, k.start)
          else -> ""
        }
        if (gap.length > MAX_DISTANCE) continue

        var score = gap.length.toDouble()
        val strong = when {
          after -> STRONG_AFTER.containsMatchIn(gap)
          before -> gap.length <= 20 && STRONG_BEFORE.containsMatchIn(gap)
          else -> true
        }
        val breaks = SENTENCE_BREAK.containsMatchIn(gap)
        if (strong && !breaks) score -= 1000
        if (breaks) score += 60
        if (k.negated) score += 30
        if (k.strong) score -= 5

        if (score < bestScore) {
          bestScore = score
          best = m.value.replace("-", "")
        }
      }
    }
    return best
  }

  private fun isDigit(c: Char?) = c != null && c in '0'..'9'
  private fun isLetter(c: Char?) = c != null && (c in 'A'..'Z' || c in 'a'..'z')

  private fun looksLikeCode(body: String, start: Int, end: Int): Boolean {
    val before = body.getOrNull(start - 1)
    val before2 = body.getOrNull(start - 2)
    val after = body.getOrNull(end)
    val after2 = body.getOrNull(end + 1)

    if ((before == '/' || before == ':') && isDigit(before2)) return false
    if ((after == '/' || after == ':') && isDigit(after2)) return false
    if (isLetter(before) || isLetter(after)) return false
    if (before == '-' && isDigit(before2)) return false
    if (after == '-' && isDigit(after2)) return false
    if ((after == '.' || after == ',') && isDigit(after2)) return false
    if ((before == '.' || before == ',') && isDigit(before2)) return false
    if (SPACED_GROUP_BEFORE.containsMatchIn(body.substring(0, start)) ||
      SPACED_GROUP_AFTER.containsMatchIn(body.substring(end))
    ) {
      return false
    }
    if (TIME_AFTER.containsMatchIn(body.substring(end))) return false

    val from = if (start > 32) start - 32 else 0
    // Dart's toLowerCase is locale-free; so is Kotlin's lowercase().
    val context = TRAILING_PUNCT.replaceFirst(body.substring(from, start).lowercase(), "")
    if (YEAR.containsMatchIn(body.substring(start, end)) && YEAR_LEAD.containsMatchIn(context)) {
      return false
    }
    return !NOT_A_CODE_BEFORE.containsMatchIn(context)
  }

  // ---- isStatedOtp ------------------------------------------------------------------------

  fun isStatedOtp(fullBody: String, code: String): Boolean {
    val body = if (fullBody.length > MAX_CHECKED) fullBody.substring(0, MAX_CHECKED) else fullBody
    for (k in KEYWORD.findAll(body)) {
      val kStart = k.range.first
      val kEnd = k.range.last + 1
      val from = if (kStart > 16) kStart - 16 else 0
      if (NOT_AN_OTP_CODE.containsMatchIn(body.substring(from, kEnd))) continue
      if (NEGATED_BEFORE.containsMatchIn(body.substring(from, kStart)) ||
        NEGATED_AFTER.containsMatchIn(body.substring(kEnd))
      ) {
        continue
      }
      if (MONEY_WORDS.containsMatchIn(k.value)) continue
      for (m in CANDIDATE.findAll(body)) {
        if (m.value.replace("-", "") != code) continue
        val mStart = m.range.first
        val mEnd = m.range.last + 1
        if (mStart >= kEnd) {
          val gap = body.substring(kEnd, mStart)
          if (MONEY_WORDS.containsMatchIn(gap)) continue
          if (gap.length <= 70 && STATED_AFTER.containsMatchIn(gap) &&
            !SENTENCE_BREAK.containsMatchIn(gap)
          ) {
            return true
          }
        } else if (mEnd <= kStart) {
          val gap = body.substring(mEnd, kStart)
          if (MONEY_WORDS.containsMatchIn(gap)) continue
          val startsStated = gap.isBlankJs() && STARTS_STATED.containsMatchIn(k.value)
          if (gap.length <= 30 && (STATED_BEFORE.containsMatchIn(gap) || startsStated)) {
            return true
          }
        }
      }
    }
    return false
  }

  /** Dart's `trim().isEmpty`: only JavaScript whitespace. */
  private val JS_BLANK = rx("^\\s*\\z")
  private fun String.isBlankJs() = JS_BLANK.containsMatchIn(this)

  // ---- validity ---------------------------------------------------------------------------

  /** "valid for 10 mins" → 600 000 ms; null when the SMS does not say. */
  fun validityMs(body: String): Long? {
    val m = VALIDITY.find(body) ?: return null
    val n = m.groupValues[1].toLong()
    val unit = m.groupValues[2].lowercase()
    return when {
      unit.startsWith("h") -> n * 3_600_000
      unit.startsWith("s") -> n * 1_000
      else -> n * 60_000
    }
  }
}
