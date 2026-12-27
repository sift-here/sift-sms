package link.vjlabs.sift.sms

import android.content.ContentResolver
import android.content.ContentUris
import android.content.ContentValues
import android.net.Uri
import android.provider.Telephony

/**
 * The writes to the phone's SMS store that only the default SMS app may make. Android
 * stops writing incoming and sent messages itself once Sift SMS holds the role, so every one of
 * these has to happen here, or the message is lost.
 */
class SmsStore(private val resolver: ContentResolver) {

  /**
   * Saves a received message, unread. Returns its row, or null if the store refused it. A store
   * without a `sub_id` column (rare, older OEM builds) gets the row without it rather than none.
   */
  fun insertReceived(address: String, body: String, sentAt: Long?, subId: Int?): Uri? {
    val values = ContentValues().apply {
      put(Telephony.Sms.ADDRESS, address)
      put(Telephony.Sms.BODY, body)
      put(Telephony.Sms.DATE, System.currentTimeMillis())
      if (sentAt != null && sentAt > 0) put(Telephony.Sms.DATE_SENT, sentAt)
      put(Telephony.Sms.READ, 0)
      put(Telephony.Sms.SEEN, 0)
      put(Telephony.Sms.TYPE, Telephony.Sms.MESSAGE_TYPE_INBOX)
    }
    return insertWithSubId(Telephony.Sms.Inbox.CONTENT_URI, values, subId)
  }

  /** Saves a message about to be sent, as "outbox" (sending). */
  fun insertOutgoing(address: String, body: String, subId: Int?): Uri? {
    val values = ContentValues().apply {
      put(Telephony.Sms.ADDRESS, address)
      put(Telephony.Sms.BODY, body)
      put(Telephony.Sms.DATE, System.currentTimeMillis())
      put(Telephony.Sms.READ, 1)
      put(Telephony.Sms.SEEN, 1)
      put(Telephony.Sms.TYPE, Telephony.Sms.MESSAGE_TYPE_OUTBOX)
    }
    return insertWithSubId(Telephony.Sms.Outbox.CONTENT_URI, values, subId)
  }

  /**
   * Messages still "sending" or "queued" long after they were handed over: the radio's answer never
   * came back — Sift SMS was killed right after Send, and the chat said "Sending" for good.
   * They become "failed", so the chat offers Retry, as Android's own Messages app did.
   * How many changed.
   */
  fun failStuckOutgoing(olderThanMs: Long): Int = resolver.update(
    Telephony.Sms.CONTENT_URI,
    ContentValues().apply { put(Telephony.Sms.TYPE, Telephony.Sms.MESSAGE_TYPE_FAILED) },
    "${Telephony.Sms.TYPE} IN (?, ?) AND ${Telephony.Sms.DATE} < ?",
    arrayOf(
      "${Telephony.Sms.MESSAGE_TYPE_OUTBOX}",
      "${Telephony.Sms.MESSAGE_TYPE_QUEUED}",
      "$olderThanMs",
    ),
  )

  /** Sending → sent / failed / sending again. */
  fun setType(row: Uri, type: Int) {
    resolver.update(row, ContentValues().apply { put(Telephony.Sms.TYPE, type) }, null, null)
  }

  /** A Retry: "sending" again, dated now. */
  fun markResending(row: Uri) {
    resolver.update(
      row,
      ContentValues().apply {
        put(Telephony.Sms.TYPE, Telephony.Sms.MESSAGE_TYPE_OUTBOX)
        put(Telephony.Sms.DATE, System.currentTimeMillis())
      },
      null,
      null,
    )
  }

  /** Delivery status for other SMS apps to see (complete / pending / failed). */
  fun setStatus(row: Uri, status: Int) {
    resolver.update(row, ContentValues().apply { put(Telephony.Sms.STATUS, status) }, null, null)
  }

  fun dateOf(row: Uri): Long? =
    resolver.query(row, arrayOf(Telephony.Sms.DATE), null, null, null)?.use { c ->
      if (c.moveToFirst()) c.getLong(0) else null
    }

  fun typeOf(row: Uri): Int? =
    resolver.query(row, arrayOf(Telephony.Sms.TYPE), null, null, null)?.use { c ->
      if (c.moveToFirst()) c.getInt(0) else null
    }

  /** Address, body and SIM of a stored message, for a resend. */
  fun outgoing(id: Long): Triple<String, String, Int?>? =
    resolver.query(
      rowOf(id),
      arrayOf(Telephony.Sms.ADDRESS, Telephony.Sms.BODY, Telephony.Sms.SUBSCRIPTION_ID),
      null, null, null,
    )?.use { c ->
      if (!c.moveToFirst()) return null
      val sub = c.getColumnIndex(Telephony.Sms.SUBSCRIPTION_ID)
      Triple(
        c.getString(0).orEmpty(),
        c.getString(1).orEmpty(),
        if (sub >= 0 && !c.isNull(sub)) c.getInt(sub) else null,
      )
    }

  /**
   * The SIM [address]'s latest message to you came in on (matched on its last 10 digits, as
   * the chat list does); null when unknown or the store has no `sub_id` column.
   */
  fun lastSubFrom(address: String): Int? = runCatching {
    val digits = address.filter(Char::isDigit)
    if (digits.length < 10) return null
    resolver.query(
      Telephony.Sms.Inbox.CONTENT_URI,
      arrayOf(Telephony.Sms.SUBSCRIPTION_ID),
      "${Telephony.Sms.ADDRESS} LIKE ?",
      arrayOf("%" + digits.takeLast(10)),
      "${Telephony.Sms.DATE} DESC",
    )?.use { c ->
      if (c.moveToFirst() && !c.isNull(0)) c.getInt(0).takeIf { it >= 0 } else null
    }
  }.getOrNull()

  /**
   * Deletes messages whose id **and** date match (ids are reused: the date makes sure it is the
   * message you saw). Returns how many rows went.
   */
  fun delete(refs: List<Pair<Long, Long>>): Int {
    var gone = 0
    for (chunk in refs.chunked(200)) { // 2 arguments each, under SQLite's 999
      val where = chunk.joinToString(" OR ") {
        "(${Telephony.Sms._ID} = ? AND ${Telephony.Sms.DATE} = ?)"
      }
      val args = chunk.flatMap { (id, date) -> listOf(id.toString(), date.toString()) }
      gone += resolver.delete(Telephony.Sms.CONTENT_URI, where, args.toTypedArray())
    }
    return gone
  }

  /**
   * Marks every unread SMS from [address] read — the notification's "Mark read":
   * a phone number by its last 10 digits, a business header by its sender part on any route
   * (AX-HDFCBK-T, VM-HDFCBK-S, HDFCBK) — as the chat list groups them. Returns how many changed.
   */
  fun markReadFrom(address: String): Int {
    val digits = address.filter(Char::isDigit)
    val header = HEADER.matchEntire(address.trim())?.groupValues?.get(1)
    val (match, args) = when {
      digits.length >= 10 ->
        "${Telephony.Sms.ADDRESS} LIKE ?" to arrayOf("%" + digits.takeLast(10))
      header != null ->
        "(${Telephony.Sms.ADDRESS} = ? OR ${Telephony.Sms.ADDRESS} LIKE ? " +
          "OR ${Telephony.Sms.ADDRESS} LIKE ?)" to arrayOf(header, "__-$header", "__-$header-_")
      else -> "${Telephony.Sms.ADDRESS} = ?" to arrayOf(address)
    }
    val values = ContentValues().apply {
      put(Telephony.Sms.READ, 1)
      put(Telephony.Sms.SEEN, 1)
    }
    return resolver.update(
      Telephony.Sms.Inbox.CONTENT_URI,
      values,
      "$match AND ${Telephony.Sms.READ} = 0",
      args,
    )
  }

  /** Marks received messages read. Returns how many rows changed. */
  fun markRead(ids: List<Long>): Int {
    if (ids.isEmpty()) return 0
    val values = ContentValues().apply {
      put(Telephony.Sms.READ, 1)
      put(Telephony.Sms.SEEN, 1)
    }
    var changed = 0
    for (chunk in ids.chunked(500)) {
      val marks = chunk.joinToString(",") { "?" }
      changed += resolver.update(
        Telephony.Sms.CONTENT_URI,
        values,
        "${Telephony.Sms._ID} IN ($marks) AND ${Telephony.Sms.READ} = 0",
        chunk.map { it.toString() }.toTypedArray(),
      )
    }
    return changed
  }

  private fun insertWithSubId(uri: Uri, values: ContentValues, subId: Int?): Uri? {
    if (subId == null) return resolver.insert(uri, values)
    val withSub = ContentValues(values).apply { put(Telephony.Sms.SUBSCRIPTION_ID, subId) }
    return try {
      resolver.insert(uri, withSub) ?: resolver.insert(uri, values)
    } catch (e: IllegalArgumentException) {
      resolver.insert(uri, values) // no sub_id column on this phone
    } catch (e: android.database.sqlite.SQLiteException) {
      resolver.insert(uri, values) // may throw again; the caller handles it
    }
  }

  companion object {
    fun rowOf(id: Long): Uri = ContentUris.withAppendedId(Telephony.Sms.CONTENT_URI, id)

    /** TRAI header: two letters, the sender part, maybe a route suffix (`-T`, `-P`). */
    private val HEADER = Regex("^[A-Za-z]{2}-([A-Za-z0-9]{2,9})(?:-[A-Za-z])?$")
  }
}
