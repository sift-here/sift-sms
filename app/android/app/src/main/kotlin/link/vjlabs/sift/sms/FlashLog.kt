package link.vjlabs.sift.sms

import android.content.ContentValues
import android.content.Context
import android.database.sqlite.SQLiteDatabase
import android.database.sqlite.SQLiteOpenHelper

/**
 * Which received messages arrived as flash SMS (class 0): the phone's SMS store has no
 * column for a message's class, so Sift SMS keeps it here, as [DeliveryLog] keeps send times. Written
 * by the receiver (Sift SMS may be closed), read by Dart for the "Flash" label and list. Keyed by the
 * store id **and** the message's date, because the store reuses ids.
 */
class FlashLog private constructor(context: Context) :
  SQLiteOpenHelper(context, "sift_flash.db", null, 1) {

  override fun onCreate(db: SQLiteDatabase) {
    db.execSQL(
      "CREATE TABLE flash (id INTEGER NOT NULL, date INTEGER NOT NULL, PRIMARY KEY (id, date))",
    )
  }

  override fun onUpgrade(db: SQLiteDatabase, oldVersion: Int, newVersion: Int) = Unit

  fun add(id: Long, date: Long) {
    val values = ContentValues().apply {
      put("id", id)
      put("date", date)
    }
    writableDatabase.insertWithOnConflict("flash", null, values, SQLiteDatabase.CONFLICT_IGNORE)
  }

  /** Marks from a backup, all or none. */
  fun restore(refs: List<Pair<Long, Long>>) = writableDatabase.run {
    beginTransaction()
    try {
      for ((id, date) in refs) add(id, date)
      setTransactionSuccessful()
    } finally {
      endTransaction()
    }
  }

  /** Deleted messages: their mark would otherwise wait for a reused id. */
  fun forget(refs: List<Pair<Long, Long>>) {
    val db = writableDatabase
    for ((id, date) in refs) db.delete("flash", "id = ? AND date = ?", arrayOf("$id", "$date"))
  }

  /** Every recorded flash message (Dart keeps those still in the store). */
  fun all(): List<MessageRef> {
    val out = ArrayList<MessageRef>()
    readableDatabase.rawQuery("SELECT id, date FROM flash", null).use { c ->
      while (c.moveToNext()) out += MessageRef(id = c.getLong(0), date = c.getLong(1))
    }
    return out
  }

  companion object {
    @Volatile private var instance: FlashLog? = null

    fun of(context: Context): FlashLog =
      instance ?: synchronized(this) {
        instance ?: FlashLog(context.applicationContext).also { instance = it }
      }
  }
}
