# Sift SMS

An SMS app for Android that sorts your messages, made for the SMS that arrive in India. It does everything on the
phone and has no permission to use the internet.

<p>
<img src="docs/inbox.png" width="24%" alt="The inbox, with tabs for Personal, Transactional, Offers, All and Starred at the bottom">
<img src="docs/bank-chat.png" width="24%" alt="A bank's messages, with a code ready to copy">
<img src="docs/search.png" width="24%" alt="Search at the bottom of the screen, with the tabs as its filter">
<img src="docs/dark.png" width="24%" alt="The inbox in dark mode">
</p>

Every message in these pictures is made up.

## What it does

- **Sorts by itself:** Personal, Transactional and Offers. You can move a sender to another tab, and it stays there.
- **Shows codes large:** a message that states a one-time code pops up as the code and who sent it, with Copy. SMS from
  promotional senders (their names end in `-P`) and flash messages arrive silently, unless they state a code.
- **Finds things:** search every message by any part of a word, in any script, inside one tab or all of them.
- **Cleans up:** delete several chats at once, with Undo. It can also clear old one-time codes when you open the app:
  you look at the list before you turn that on, starred ones are kept, and there is no Undo for it.
- **Knows two SIMs:** each message says which SIM it came to. A reply goes out from the SIM of the chat's last message,
  and you can switch it.
- **Backs up what your phone doesn't keep:** stars, the tabs you moved senders to and what you have read, in one file
  without any message text. The messages themselves stay in your phone's own store.
- **Works in light and dark**, with large text, and with a screen reader.

It needs Android 8 or newer.

**Not there yet:** RCS chat, scheduled messages, a backup of the messages themselves, and **picture messages (MMS)**.
While Sift SMS is your SMS app, a picture message sent to you is lost: Sift SMS tells you one came, but can't keep it,
and no other app gets it later.

## Install

Download the APK from [Releases](../../releases). Most phones need the `arm64-v8a` one. Open it, then let Sift SMS be
your SMS app when it asks; you can switch back at any time in Android's settings.

**Your phone may block it.** Google Play Protect
[stops apps that read SMS](https://developers.google.com/android/play-protect/warning-dev-guidance) when they are
downloaded with a browser, in India and some other countries, because scam apps ask for the same permission. That is a
rule about the permission, not a finding about this app. If it happens to you, you can build the app yourself and
install it from a computer, as below.

Only install it from this page. Each release lists the SHA-256 of its files, so you can check what you downloaded. A
copy you built yourself has a different signature: to change between the two you uninstall first, which loses your
stars and settings: back up first, in Storage, and restore after. Your messages stay on the phone.

## Privacy

The app can't connect to the internet, so it can't upload your messages. [PRIVACY.md](PRIVACY.md) says what it reads,
what it keeps, and why it asks for each permission. A test fails if anyone adds the internet permission to the app's
manifest.

## Build it

You need [Flutter](https://docs.flutter.dev/get-started/install) (made with 3.41.6), the Android SDK and Java 17. The
first build downloads the packages it uses, SQLite among them. From the top folder:

```
cd app
flutter pub get
flutter test
flutter build apk --release
flutter install --release
```

The tests of the sorting rules, then of the Android side, each from the top folder:

```
cd packages/sms_classifier && dart test
```

```
cd app/android && ./gradlew :app:testDebugUnitTest
```

`gradlew` (`gradlew.bat` on Windows) appears after the first `flutter build`.

The pop-up uses a Kotlin copy of the code finder, `OtpCheck.kt`. Change both: one file of cases,
`packages/sms_classifier/test/fixtures/stated_otp.tsv`, tests the two alike.

After changing `app/pigeons/sms_api.dart` run `dart run pigeon --input pigeons/sms_api.dart` in `app/`; after changing
the tables in `db.dart`, `dart run build_runner build`.

## Where things are

| Folder | What |
|---|---|
| `app/lib/features/sms/ui` | the screens |
| `app/lib/features/sms/data` | the app's copy of your messages, kept in step with the phone's own SMS store |
| `app/android/app/src/main/kotlin` | being the phone's SMS app: receiving, sending, notifications |
| `packages/sms_classifier` | the sorting rules and the code finder, in plain Dart |

## Help

A message in the wrong tab is the most useful thing to report. **Never paste a real SMS** into an issue: change the
names, numbers, amounts and codes first, and keep the sender's ID (such as `AX-HDFCBK-T`) and the wording.

Found a security problem? Use **Report a vulnerability** under the Security tab, not an issue.

## Licence

[GPL-3.0](LICENSE), version 3 only. You may use, change and share it. If you share the app, changed or not, share its
source too, under the same licence. The icons inside the app are Google's Material Icons (Apache License 2.0).
