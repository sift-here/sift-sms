# Privacy

**Sift SMS has no internet permission, so it cannot connect to a server itself.** It has no account, no ads, no
analytics and no crash reports.

## What it reads and keeps

- **Your SMS.** They live in Android's own SMS store, which every SMS app on the phone shares. Sift SMS keeps its own
  copy in its private storage, sorted and ready to search. Uninstalling Sift SMS deletes that copy; the messages stay
  on your phone.
- **Your contacts.** Read to show names in place of numbers and to pick who a new message goes to. The names of people
  you have messages from are kept with that copy, so search can find them.
- **Your choices.** Stars, the tabs you moved senders to, settings, how far you have read each chat, which messages
  came as flash SMS, and when a message you sent went out and was delivered. They go when you uninstall it. Whether a
  message was read, and whether a sent one was delivered, is also written next to it in Android's own store.

Sift SMS's own copy, stars and settings are not in Android's cloud backup or its transfer to a new phone. A backup you
make yourself, below, takes the stars and most of the settings along. **Your phone's own backup may still include your
SMS and contacts:** that is a setting of the phone, whichever SMS app you use.

## What leaves the app

- An SMS you send, through your mobile network. It asks the network to say when it was delivered.
- Its notifications show the text of new messages. An app you gave notification access, a paired watch or a car can read
  them, as with any SMS app.
- A link, number or address you tap, opened in your browser, phone or mail app.
- A number you add to your contacts, given to the contacts app.
- A backup, if you make one. Storage, Back up, saves one file where you say in Android's own file screen. **No message
  text is in it.** It holds your stars, the tabs you moved senders to, how far you have read each chat, which messages
  were flash SMS, when the ones you sent went out and were delivered, and how long codes are kept. To find those
  messages again it names each by its time, its length, and the number or sender it came from or went to. The file is
  not locked, and uninstalling doesn't delete it.
- Text you share, given to the app you pick. Text you copy goes to Android's clipboard.

## What it deletes

What you delete, after a chance to undo. And old one-time codes, if you turn that on: those go without an undo.
As your SMS app it deletes from Android's own store, so the message is gone from the phone.

## Permissions

| Permission | Why |
|---|---|
| `READ_SMS` | show, sort and search your messages |
| `RECEIVE_SMS` | get new messages |
| `SEND_SMS` | send yours |
| `RECEIVE_MMS` | tell you a picture message came (it can't show them yet) |
| `RECEIVE_WAP_PUSH` | the way Android announces a picture message |
| `READ_CONTACTS` | names in place of numbers |
| `READ_PHONE_STATE` | which SIM cards the phone has, to choose one and label messages |
| `POST_NOTIFICATIONS` | tell you about new messages |

Android's build tools add one more, `DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION`. It is private to the app and lets it do
nothing. A build made for development also has the internet permission, which Flutter's tools need; the builds in
Releases don't.
