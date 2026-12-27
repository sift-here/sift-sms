import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sift_sms/shell/launch_targets.dart';

/// The real LaunchTargets against a mocked 'sift/launch' channel —
/// the method names and argument checks MainActivity.kt relies on.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('sift/launch');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  /// Sends a call from "Android" to Dart, as `invokeMethod` in Kotlin does.
  Future<void> fromAndroid(String method, Object? args) async {
    await messenger.handlePlatformMessage(
      channel.name,
      channel.codec.encodeMethodCall(MethodCall(method, args)),
      (_) {},
    );
  }

  tearDown(() {
    messenger.setMockMethodCallHandler(channel, null); // Dart → "Android"
    LaunchTargets.resetForTest(channel); // "Android" → Dart, and owners
  });

  test('leave asks Android to move Sift SMS to the back; the system pop only '
      'when Android says no', () async {
    final calls = <String>[];
    var answer = true;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      return answer;
    });
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      calls.add(call.method);
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    await LaunchTargets().leave();
    expect(calls, ['moveToBack']);
    answer = false;
    await LaunchTargets().leave();
    expect(calls, ['moveToBack', 'moveToBack', 'SystemNavigator.pop']);
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      throw PlatformException(code: 'failed');
    });
    await LaunchTargets().leave(); // Android threw: still leaves
    expect(calls.sublist(3), ['moveToBack', 'SystemNavigator.pop']);
  });

  test('take asks Android with takeTarget and returns its answer', () async {
    final calls = <String>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      return 'sms';
    });
    expect(await LaunchTargets().take(), 'sms');
    expect(calls, ['takeTarget']);
  });

  test('take is null when Android has nothing', () async {
    messenger.setMockMethodCallHandler(channel, (call) async => null);
    expect(await LaunchTargets().take(), isNull);
  });

  test('take is null without the Android side', () async {
    expect(await LaunchTargets().take(), isNull);
  });

  test('open with a String reaches the listener; other calls do not', () async {
    final got = <String>[];
    final launch = LaunchTargets();
    void onOpen(String t) => got.add(t);
    launch.listen(onOpen);
    await fromAndroid('open', 'sms');
    await fromAndroid('open', 42);
    await fromAndroid('somethingElse', 'sms');
    expect(got, ['sms']);
    launch.stop(onOpen);
  });

  test("an old owner's stop leaves the new owner's handler in place", () async {
    final got = <String>[];
    void oldOwner(String t) => got.add('old $t');
    void newOwner(String t) => got.add('new $t');
    LaunchTargets().listen(oldOwner);
    LaunchTargets().listen(newOwner); // e.g. a replaced app state
    LaunchTargets().stop(oldOwner); // the old state's dispose, after
    await fromAndroid('open', 'sms');
    expect(got, ['new sms']);

    LaunchTargets().stop(newOwner);
    await fromAndroid('open', 'sms');
    expect(got, ['new sms']); // handler gone
  });

  test('compose targets from sms: links decode number and text', () {
    expect(
      LaunchTargets.parseCompose('compose:%2B919800000001:Hi%20there%3A%29'),
      (to: '+919800000001', body: 'Hi there:)'),
    );
    expect(LaunchTargets.parseCompose('compose:9800000001'), (
      to: '9800000001',
      body: '',
    ));
    expect(LaunchTargets.parseCompose('compose::'), (to: '', body: ''));
    expect(LaunchTargets.parseCompose('compose:%E0%A4:x'), (
      to: '%E0%A4',
      body: 'x',
    ));
    expect(LaunchTargets.parseCompose('sms'), isNull);
  });
}
