package link.vjlabs.sift

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.provider.DocumentsContract
import android.provider.OpenableColumns
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.IOException
import java.util.concurrent.Executors

/**
 * A backup's way out of the app and back in, through Android's own file screens, so no storage permission.
 * Dart puts the finished file in [dir] and [save] copies it where you choose; [pick] copies the file you choose into
 * [dir]. One question at a time. Errors: `no_screen` (the phone has no file screen), `no_room`, `copy`.
 */
class BackupFiles(private val activity: Activity) : MethodChannel.MethodCallHandler {
  private val app: Context = activity.applicationContext
  private val worker = Executors.newSingleThreadExecutor()
  private val main = Handler(Looper.getMainLooper())

  private class Asked(val request: Int, val file: File, val result: MethodChannel.Result)

  /** Main thread. */
  private var asked: Asked? = null

  init {
    // Android may have closed the app behind its file screen: a copy left then is not locked, so it goes.
    worker.execute { clean(app, olderThan = 60 * 60_000L) }
  }

  override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
    when (call.method) {
      "dir" -> result.success(dir(app).path)
      "save" -> save(File(call.argument<String>("path")!!), call.argument("name")!!, call.argument("type")!!, result)
      "pick" -> pick(result)
      "clean" -> {
        clean(app)
        result.success(null)
      }
      else -> result.notImplemented()
    }
  }

  private fun save(file: File, name: String, type: String, result: MethodChannel.Result) = ask(
    Asked(REQUEST_SAVE, file, result),
    Intent(Intent.ACTION_CREATE_DOCUMENT).addCategory(Intent.CATEGORY_OPENABLE).setType(type)
      .putExtra(Intent.EXTRA_TITLE, name),
  )

  // Any type: a file that came through another app may have lost its own, and would be greyed out.
  private fun pick(result: MethodChannel.Result) = ask(
    Asked(REQUEST_PICK, File(dir(app), PICKED), result),
    Intent(Intent.ACTION_OPEN_DOCUMENT).addCategory(Intent.CATEGORY_OPENABLE).setType("*/*"),
  )

  private fun ask(next: Asked, intent: Intent) {
    asked?.result?.success(null) // an older question never answered
    asked = next
    @Suppress("DEPRECATION")
    runCatching { activity.startActivityForResult(intent, next.request) }.onFailure {
      asked = null
      next.result.error("no_screen", null, null)
    }
  }

  /** From the activity; true when it was ours. Null to Dart: you went back without choosing. */
  fun onActivityResult(request: Int, resultCode: Int, data: Intent?): Boolean {
    if (request != REQUEST_SAVE && request != REQUEST_PICK) return false
    val uri = data?.data?.takeIf { resultCode == Activity.RESULT_OK }
    val a = asked?.takeIf { it.request == request }
    if (a == null) {
      // Android closed the app behind its file screen: nobody waits for this file, so no empty one stays.
      if (uri != null && request == REQUEST_SAVE) worker.execute { if (isEmpty(uri)) delete(uri) }
      return true
    }
    asked = null
    if (uri == null) {
      a.result.success(null)
      return true
    }
    worker.execute {
      val answer = runCatching { if (request == REQUEST_SAVE) write(a.file, uri) else read(uri, a.file) }
      main.post {
        answer.fold({ a.result.success(it) }, { a.result.error(if (it is NoRoom) "no_room" else "copy", null, null) })
      }
    }
    return true
  }

  /** -> the name it got there. */
  private fun write(from: File, uri: Uri): String {
    var started = false
    try {
      // "wt": a file you chose to replace may be longer than this one.
      val out = runCatching { app.contentResolver.openOutputStream(uri, "wt") }.getOrNull()
        ?: app.contentResolver.openOutputStream(uri) ?: throw IOException("no stream")
      out.use { o ->
        from.inputStream().use {
          started = true
          it.copyTo(o)
        }
      }
    } catch (t: Throwable) {
      // Half a backup is no backup. One you chose to replace and we never got to is still yours.
      if (started || isEmpty(uri)) delete(uri)
      throw t
    }
    return name(uri) ?: from.name
  }

  /** -> the copy's path. */
  private fun read(uri: Uri, to: File): String {
    try {
      val from = app.contentResolver.openInputStream(uri) ?: throw IOException("no stream")
      from.use { i -> to.outputStream().use { copy(i, it, to) } }
    } catch (t: Throwable) {
      to.delete()
      throw t
    }
    return to.path
  }

  private fun name(uri: Uri): String? = runCatching {
    app.contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use { c ->
      if (c.moveToFirst()) c.getString(0) else null
    }
  }.getOrNull()

  /** A file Android has just made for us; false when it can't be told. */
  private fun isEmpty(uri: Uri): Boolean = runCatching {
    app.contentResolver.query(uri, arrayOf(OpenableColumns.SIZE), null, null, null)?.use { c ->
      c.moveToFirst() && !c.isNull(0) && c.getLong(0) == 0L
    }
  }.getOrNull() == true

  private fun delete(uri: Uri) {
    runCatching { DocumentsContract.deleteDocument(app.contentResolver, uri) }
  }

  fun dispose() {
    asked = null
    worker.shutdown()
  }

  /** The phone is nearly full: said as such, before it is. */
  class NoRoom : IOException("no room")

  companion object {
    private const val REQUEST_SAVE = 4231
    private const val REQUEST_PICK = 4232
    private const val PICKED = "picked"

    /** What a full phone still needs for everything else. */
    private const val KEEP_FREE = 50L * 1024 * 1024

    /** Private to the app; Android may empty it, and every backup and restore does when it ends. */
    fun dir(context: Context): File = File(context.cacheDir, "backup").apply { mkdirs() }

    fun clean(context: Context, olderThan: Long = 0L) {
      val until = System.currentTimeMillis() - olderThan
      dir(context).listFiles()?.forEach { if (olderThan == 0L || it.lastModified() < until) it.delete() }
    }

    fun hasRoom(dir: File, bytes: Long): Boolean = dir.usableSpace - bytes > KEEP_FREE

    /** Copies all of [from], stopping with [NoRoom] before the phone is full. */
    fun copy(from: java.io.InputStream, to: java.io.OutputStream, file: File) {
      val buffer = ByteArray(1 shl 16)
      var sinceCheck = Long.MAX_VALUE
      while (true) {
        val n = from.read(buffer)
        if (n < 0) return
        if (sinceCheck > CHECK_EVERY) {
          if (!hasRoom(file.parentFile!!, CHECK_EVERY)) throw NoRoom()
          sinceCheck = 0
        }
        to.write(buffer, 0, n)
        sinceCheck += n
      }
    }

    private const val CHECK_EVERY = 8L * 1024 * 1024
  }
}
