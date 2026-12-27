package link.vjlabs.sift

import android.app.ActivityManager
import android.content.Intent
import android.os.Build
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * The part of [MainActivity] that isn't about SMS: a target from a notification, a link or another app handed to Dart
 * on the `sift/launch` channel, Back on the first screen moving the app out of sight, and the guard against a second
 * MainActivity on the same task. [MainActivity] adds the SMS module and says which targets are its own.
 */
abstract class SiftActivity : FlutterActivity() {
  /** The target a launch asked for, until Dart takes it. */
  private var pendingTarget: String? = null
  private var launchChannel: MethodChannel? = null
  private var backupChannel: MethodChannel? = null
  private var backupFiles: BackupFiles? = null

  /** This app's target in [intent]'s [EXTRA_TARGET], or null for anything else. */
  protected abstract fun targetOf(intent: Intent): String?

  /** Sets up this app's module on the engine. */
  protected abstract fun configureModule(flutterEngine: FlutterEngine)

  /** Undoes [configureModule]. */
  protected abstract fun cleanUpModule(flutterEngine: FlutterEngine)

  override fun onCreate(savedInstanceState: Bundle?) {
    // A launch Android doesn't match to the task's first intent, while another app's activity
    // (e.g. the permission dialog) is on top, stacks a second MainActivity — two Flutter engines
    // on one database (seen on a phone). Close such a duplicate at once;
    // the app below it, dialog included, comes back.
    val duplicate = isDuplicateOfTaskRoot()
    // A restored activity keeps its original intent; don't re-open the target then.
    if (!duplicate && savedInstanceState == null) pendingTarget = launchTarget(intent)
    super.onCreate(savedInstanceState)
    if (duplicate) finish()
  }

  override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
    super.configureFlutterEngine(flutterEngine)
    configureModule(flutterEngine)
    // Android's file screens for Back up and Restore.
    val files = BackupFiles(this).also { backupFiles = it }
    backupChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, BACKUP_CHANNEL)
      .also { it.setMethodCallHandler(files) }
    launchChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, LAUNCH_CHANNEL).also {
      it.setMethodCallHandler { call, result ->
        when (call.method) {
          "takeTarget" -> {
            result.success(pendingTarget)
            pendingTarget = null
          }
          // Back on the first screen. Like Back on any app's first screen (Android
          // 12+): out of sight, not finished — the next open is warm, not a cold start with a
          // full sync.
          "moveToBack" -> result.success(moveTaskToBack(true))
          else -> result.notImplemented()
        }
      }
    }
  }

  /**
   * The app already running and on top (singleTop): a notification's or a link's open arrives
   * here. When something else is on top of the app (a permission dialog), Android only brings the
   * task to the front and this is not called — the dialog stays, the open is dropped.
   */
  override fun onNewIntent(intent: Intent) {
    super.onNewIntent(intent)
    setIntent(intent)
    val target = launchTarget(intent) ?: return
    val channel = launchChannel
    if (channel == null) pendingTarget = target else channel.invokeMethod("open", target)
  }

  @Deprecated("FlutterActivity still routes results here")
  override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
    if (backupFiles?.onActivityResult(requestCode, resultCode, data) == true) return
    @Suppress("DEPRECATION")
    super.onActivityResult(requestCode, resultCode, data)
  }

  override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
    backupChannel?.setMethodCallHandler(null)
    backupChannel = null
    backupFiles?.dispose()
    backupFiles = null
    launchChannel?.setMethodCallHandler(null)
    launchChannel = null
    cleanUpModule(flutterEngine)
    super.cleanUpFlutterEngine(flutterEngine)
  }

  /**
   * Not the root, and the task's root is already this app's MainActivity (not, say, a leftover
   * dialog). Any doubt (a task vanishing mid-read throws from getTaskInfo) means "not a duplicate".
   */
  private fun isDuplicateOfTaskRoot(): Boolean {
    if (isTaskRoot) return false
    return runCatching {
      val tasks = getSystemService(ActivityManager::class.java)?.appTasks.orEmpty()
      val info = tasks
        .mapNotNull { runCatching { it.taskInfo }.getOrNull() }
        .firstOrNull {
          @Suppress("DEPRECATION")
          (if (Build.VERSION.SDK_INT >= 29) it.taskId else it.id) == taskId
        }
      info?.baseActivity?.className == javaClass.name
    }.getOrDefault(false)
  }

  private fun launchTarget(intent: Intent?): String? = when {
    intent == null -> null
    // Reopened from recents: the task's first intent is replayed — don't jump to the target again.
    intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0 -> null
    else -> targetOf(intent)
  }

  companion object {
    /** The target a notification, ComposeActivity or a shortcut puts on its intent. */
    const val EXTRA_TARGET = "link.vjlabs.sift.TARGET"
    private const val LAUNCH_CHANNEL = "sift/launch"
    private const val BACKUP_CHANNEL = "sift/backup"
  }
}
