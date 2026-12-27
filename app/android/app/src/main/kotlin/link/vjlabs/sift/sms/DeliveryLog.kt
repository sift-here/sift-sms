package link.vjlabs.sift.sms

import android.content.ContentValues
import android.content.Context
import android.database.sqlite.SQLiteDatabase
import android.database.sqlite.SQLiteOpenHelper

/**
 * When each message Sift SMS sent went out and was delivered (the ticks in a chat): the phone's
 * SMS store keeps no such times, so Sift SMS keeps them here. Written by the sent / delivered
 * receivers (Sift SMS may be closed), read by Dart for the ✓ / ✓✓ and the times on tap. Keyed by the
 * store id **and** the message's date, because the store reuses ids.
 */
class DeliveryLog private constructor(context: Context) :
  SQLiteOpenHelper(context, "sift_delivery.db", null, 1) {

  override fun onCreate(db: SQLiteDatabase) {
    db.execSQL(
      "CREATE TABLE delivery (id INTEGER NOT NULL, date INTEGER NOT NULL, " +
        "sent_at INTEGER, delivered_at INTEGER, failed INTEGER NOT NULL DEFAULT 0, " +
        "PRIMARY KEY (id, date))",
    )
  }

  override fun onUpgrade(db: SQLiteDatabase, oldVersion: Int, newVersion: Int) = Unit

  /** A new send (or a resend): clears earlier times for that row. */
  fun started(id: Long, date: Long) = upsert(id, date) {
    putNull("sent_at"); putNull("delivered_at"); put("failed", 0)
  }

  fun sent(id: Long, date: Long, at: Long) = upsert(id, date) { put("sent_at", at) }

  fun failed(id: Long, date: Long) = upsert(id, date) { put("failed", 1) }

  fun delivered(id: Long, date: Long, at: Long) = upsert(id, date) { put("delivered_at", at) }

  /** A row from a backup; one already here stays as it is. */
  fun restore(id: Long, date: Long, sentAt: Long?, deliveredAt: Long?, failed: Boolean) {
    val values = ContentValues().apply {
      put("id", id)
      put("date", date)
      if (sentAt == null) putNull("sent_at") else put("sent_at", sentAt)
      if (deliveredAt == null) putNull("delivered_at") else put("delivered_at", deliveredAt)
      put("failed", if (failed) 1 else 0)
    }
    writableDatabase.insertWithOnConflict("delivery", null, values, SQLiteDatabase.CONFLICT_IGNORE)
  }

  /** Rows from a backup, all or none; a row already here stays as it is. */
  fun restore(rows: List<DeliveryState>) = writableDatabase.run {
    beginTransaction()
    try {
      for (r in rows) restore(r.id, r.date, r.sentAt, r.deliveredAt, r.failed)
      setTransactionSuccessful()
    } finally {
      endTransaction()
    }
  }

  /** Deleted messages: their times would otherwise wait for a reused id. */
  fun forget(refs: List<Pair<Long, Long>>) {
    val db = writableDatabase
    for ((id, date) in refs) db.delete("delivery", "id = ? AND date = ?", arrayOf("$id", "$date"))
  }

  /** Times for these store ids (matching dates are checked by the caller). */
  fun states(ids: List<Long>): List<DeliveryState> {
    if (ids.isEmpty()) return emptyList()
    val out = ArrayList<DeliveryState>()
    for (chunk in ids.chunked(500)) {
      readableDatabase.rawQuery(
        "SELECT id, date, sent_at, delivered_at, failed FROM delivery WHERE id IN (" +
          chunk.joinToString(",") { "?" } + ")",
        chunk.map { it.toString() }.toTypedArray(),
      ).use { c ->
        while (c.moveToNext()) {
          out += DeliveryState(
            id = c.getLong(0),
            date = c.getLong(1),
            sentAt = if (c.isNull(2)) null else c.getLong(2),
            deliveredAt = if (c.isNull(3)) null else c.getLong(3),
            failed = c.getInt(4) != 0,
          )
        }
      }
    }
    return out
  }

  private fun upsert(id: Long, date: Long, fill: ContentValues.() -> Unit) {
    val db = writableDatabase
    val values = ContentValues().apply(fill)
    val changed = db.update("delivery", values, "id = ? AND date = ?", arrayOf("$id", "$date"))
    if (changed == 0) {
      values.put("id", id)
      values.put("date", date)
      db.insertWithOnConflict("delivery", null, values, SQLiteDatabase.CONFLICT_IGNORE)
    }
  }

  companion object {
    @Volatile private var instance: DeliveryLog? = null

    fun of(context: Context): DeliveryLog =
      instance ?: synchronized(this) {
        instance ?: DeliveryLog(context.applicationContext).also { instance = it }
      }
  }
}
