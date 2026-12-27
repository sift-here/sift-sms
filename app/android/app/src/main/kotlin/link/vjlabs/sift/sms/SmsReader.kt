package link.vjlabs.sift.sms

import android.content.ContentResolver
import android.database.Cursor
import android.database.sqlite.SQLiteException
import android.os.Handler
import android.os.Looper
import android.provider.ContactsContract
import android.provider.Telephony
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors

/**
 * Reads the phone's SMS store and contacts for the Dart side.
 *
 * All queries run on one background thread; replies go back on the main looper.
 * Paging is by provider `_id`, with `LIMIT` in the sort clause where the provider
 * accepts it (verified on MIUI / Android 13) and a bounded cursor walk where not.
 */
class SmsReader(private val resolver: ContentResolver) : SmsHostApi {
  private val worker: ExecutorService = Executors.newSingleThreadExecutor()
  private val main = Handler(Looper.getMainLooper())

  override fun queryMessages(afterId: Long, limit: Long, callback: (Result<SmsPage>) -> Unit) {
    run(callback) { readMessages(afterId, limit.coerceIn(1, MAX_PAGE)) }
  }

  override fun countMessages(callback: (Result<Long>) -> Unit) {
    run(callback) {
      resolver.query(Telephony.Sms.CONTENT_URI, arrayOf(Telephony.Sms._ID), null, null, null)
        ?.use { it.count.toLong() } ?: 0L
    }
  }

  override fun queryContactNumbers(callback: (Result<List<ContactNumber>>) -> Unit) {
    run(callback) { readContacts() }
  }

  override fun queryIdStates(callback: (Result<List<SmsIdState>>) -> Unit) {
    run(callback) { readIdStates() }
  }

  override fun queryMessagesByIds(ids: List<Long>, callback: (Result<List<SmsMessage>>) -> Unit) {
    run(callback) { readByIds(ids.take(MAX_IDS)) }
  }

  fun dispose() = worker.shutdown()

  // Both fields are touched only on the single worker thread.

  /** null = not tried yet; false = this provider rejected `LIMIT` in the sort clause. */
  private var limitInSort: Boolean? = null

  /** The provider's columns, read once — projecting a missing column fails the whole query. */
  private var smsColumns: Set<String>? = null

  private fun columns(): Set<String> = smsColumns ?: (
    resolver.query(Telephony.Sms.CONTENT_URI, null, "${Telephony.Sms._ID} < 0", null, null)
      ?.use { it.columnNames.toSet() } ?: emptySet()
  ).also { smsColumns = it }

  /**
   * One page. Prefers `ORDER BY _id ASC LIMIT n` (each page then costs only its own rows);
   * a provider that rejects it gets the plain query and a bounded cursor walk instead.
   * `LIMIT` is switched off only when the plain query then works — so a transient or
   * unrelated error never turns it off.
   */
  private fun pageCursor(projection: Array<String>, afterId: Long, limit: Long): Cursor? {
    val selection = "${Telephony.Sms._ID} > ?"
    val args = arrayOf(afterId.toString())
    val order = "${Telephony.Sms._ID} ASC"
    fun plain() = resolver.query(Telephony.Sms.CONTENT_URI, projection, selection, args, order)
    if (limitInSort == false) return plain()
    return try {
      resolver.query(
        Telephony.Sms.CONTENT_URI, projection, selection, args, "$order LIMIT ${limit + 1}",
      ).also { limitInSort = true }
    } catch (e: IllegalArgumentException) {
      plain().also { limitInSort = false }
    } catch (e: SQLiteException) {
      plain().also { limitInSort = false }
    }
  }

  private fun projection(): Array<String> = arrayOf(
    Telephony.Sms._ID,
    Telephony.Sms.THREAD_ID,
    Telephony.Sms.ADDRESS,
    Telephony.Sms.BODY,
    Telephony.Sms.DATE,
    Telephony.Sms.TYPE,
    Telephony.Sms.READ,
  ) + listOf(Telephony.Sms.SUBSCRIPTION_ID, Telephony.Sms.DATE_SENT).filter { it in columns() }

  /** Column positions of one cursor, resolved once per query. */
  private class Cols(c: Cursor) {
    val id = c.getColumnIndexOrThrow(Telephony.Sms._ID)
    val thread = c.getColumnIndexOrThrow(Telephony.Sms.THREAD_ID)
    val address = c.getColumnIndexOrThrow(Telephony.Sms.ADDRESS)
    val body = c.getColumnIndexOrThrow(Telephony.Sms.BODY)
    val date = c.getColumnIndexOrThrow(Telephony.Sms.DATE)
    val type = c.getColumnIndexOrThrow(Telephony.Sms.TYPE)
    val read = c.getColumnIndexOrThrow(Telephony.Sms.READ)
    // Only projected when the provider has them (see columns()): -1 when not.
    val sub = c.getColumnIndex(Telephony.Sms.SUBSCRIPTION_ID)
    val sent = c.getColumnIndex(Telephony.Sms.DATE_SENT)
  }

  private fun row(c: Cursor, k: Cols) = SmsMessage(
    id = c.getLong(k.id),
    threadId = if (c.isNull(k.thread)) 0L else c.getLong(k.thread),
    address = c.getString(k.address) ?: "",
    body = c.getString(k.body) ?: "",
    date = if (c.isNull(k.date)) 0L else c.getLong(k.date),
    type = if (c.isNull(k.type)) 0L else c.getLong(k.type),
    read = !c.isNull(k.read) && c.getInt(k.read) != 0,
    subId = if (k.sub < 0 || c.isNull(k.sub)) null else c.getLong(k.sub),
    // AOSP leaves date_sent at 0 for sent messages: 0 means unknown.
    dateSent = if (k.sent < 0 || c.isNull(k.sent)) null else c.getLong(k.sent).takeIf { it > 0 },
  )

  private fun readMessages(afterId: Long, limit: Long): SmsPage {
    val messages = ArrayList<SmsMessage>()
    var lastId = afterId
    var hasMore = false
    pageCursor(projection(), afterId, limit)?.use { c ->
      val k = Cols(c)
      while (c.moveToNext()) {
        if (messages.size >= limit) {
          hasMore = true
          break
        }
        val r = row(c, k)
        messages.add(r)
        // max, not last: a provider that re-sorts can then only repeat rows, never skip them.
        lastId = maxOf(lastId, r.id)
      }
    }
    return SmsPage(messages = messages, lastId = lastId, hasMore = hasMore)
  }

  private fun readByIds(ids: List<Long>): List<SmsMessage> {
    if (ids.isEmpty()) return emptyList()
    val out = ArrayList<SmsMessage>(ids.size)
    val placeholders = ids.joinToString(",") { "?" }
    resolver.query(
      Telephony.Sms.CONTENT_URI,
      projection(),
      "${Telephony.Sms._ID} IN ($placeholders)",
      ids.map { it.toString() }.toTypedArray(),
      "${Telephony.Sms._ID} ASC",
    )?.use { c ->
      val k = Cols(c)
      while (c.moveToNext()) out.add(row(c, k))
    }
    return out
  }

  private fun readIdStates(): List<SmsIdState> {
    val out = ArrayList<SmsIdState>()
    // A null cursor means the provider was not reachable — that is an error, not
    // "no messages" (which would make the sync delete Sift SMS's whole copy).
    val cursor = resolver.query(
      Telephony.Sms.CONTENT_URI,
      arrayOf(Telephony.Sms._ID, Telephony.Sms.DATE, Telephony.Sms.READ, Telephony.Sms.TYPE),
      null,
      null,
      null,
    ) ?: throw IllegalStateException("SMS provider unavailable")
    cursor.use { c ->
      while (c.moveToNext()) {
        out.add(
          SmsIdState(
            id = c.getLong(0),
            date = if (c.isNull(1)) 0L else c.getLong(1),
            read = !c.isNull(2) && c.getInt(2) != 0,
            type = if (c.isNull(3)) 0L else c.getLong(3),
          ),
        )
      }
    }
    return out
  }

  private fun readContacts(): List<ContactNumber> {
    val phone = ContactsContract.CommonDataKinds.Phone.CONTENT_URI
    val projection = arrayOf(
      ContactsContract.CommonDataKinds.Phone.NUMBER,
      ContactsContract.CommonDataKinds.Phone.DISPLAY_NAME,
      // Which person a number belongs to, and its label (Mobile, Work, …).
      ContactsContract.CommonDataKinds.Phone.CONTACT_ID,
      ContactsContract.CommonDataKinds.Phone.TYPE,
      ContactsContract.CommonDataKinds.Phone.LABEL,
    )
    val out = ArrayList<ContactNumber>()
    // A fixed order, so a number saved under two people resolves the same way every time.
    val order = "${ContactsContract.CommonDataKinds.Phone.CONTACT_ID} ASC"
    resolver.query(phone, projection, null, null, order)?.use { c ->
      val number = c.getColumnIndexOrThrow(ContactsContract.CommonDataKinds.Phone.NUMBER)
      val name = c.getColumnIndexOrThrow(ContactsContract.CommonDataKinds.Phone.DISPLAY_NAME)
      val contact = c.getColumnIndex(ContactsContract.CommonDataKinds.Phone.CONTACT_ID)
      val type = c.getColumnIndex(ContactsContract.CommonDataKinds.Phone.TYPE)
      val label = c.getColumnIndex(ContactsContract.CommonDataKinds.Phone.LABEL)
      while (c.moveToNext()) {
        val n = c.getString(number) ?: continue
        out.add(
          ContactNumber(
            number = n,
            name = c.getString(name) ?: "",
            contactId = if (contact >= 0 && !c.isNull(contact)) c.getLong(contact) else null,
            type = if (type >= 0 && !c.isNull(type)) c.getLong(type) else null,
            label = if (type >= 0 && !c.isNull(type)) {
              runCatching {
                ContactsContract.CommonDataKinds.Phone.getTypeLabel(
                  android.content.res.Resources.getSystem(), c.getInt(type),
                  if (label >= 0) c.getString(label) else null,
                ).toString()
              }.getOrNull()
            } else {
              null
            },
          ),
        )
      }
    }
    return out
  }

  private fun <T> run(callback: (Result<T>) -> Unit, block: () -> T) {
    worker.execute {
      val result = try {
        Result.success(block())
      } catch (e: SecurityException) {
        Result.failure(FlutterError("permission_denied", "Permission missing for this read", null))
      } catch (e: Exception) {
        Result.failure(FlutterError("read_failed", e.javaClass.simpleName, null))
      }
      main.post { callback(result) }
    }
  }

  private companion object {
    const val MAX_PAGE = 2000L
    const val MAX_IDS = 500
  }
}
