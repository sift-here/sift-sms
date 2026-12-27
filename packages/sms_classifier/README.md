# sms_classifier

Pure-Dart package that sorts an SMS into one of three tabs (Personal, Transactional, Offers) and
finds one-time codes. No Flutter dependency, so it runs in tests and background isolates.

It works by rules, in order, and the first match wins: a tab you chose for the sender, a saved
contact, a plain phone number, the letter Indian business senders end in (`-T`, `-S`, `-G`, `-P`), and
only then the wording. The cases it is held to are in `test/fixtures`; every message there is invented.

```
dart test
```
