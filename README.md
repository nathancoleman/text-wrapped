# Text Wrapped

A Wrapped-style recap of your entire Messages thread with one person (or group chat), for iPhone and Mac.

![Text Wrapped screenshots](docs/screenshots.jpg)

![Memorable moments](docs/moments.jpg)

![Each year in the style of its iOS](docs/eras.jpg)

Pick a thread and tap through a story of it. It opens with your photo and your friend's (their contact photo; yours from your Mac's My Card, or picked once in the iPhone app, since iOS doesn't let apps read your own card). The story walks forward through the years, and each year's chapter is dressed as the iOS of that year: pinstripes and glossy bubbles for iOS 4–6, flat ultra-thin type for iOS 7–10, bold titles for iOS 11–12, dark mode for iOS 13, widgets for iOS 14–18, and Liquid Glass for today.


- Where it started: the date and the first text, plus the first photo
- The big dates: first photo, first "love you" (and who said it first), message #10,000, back in touch after a quiet spell
- Messages that landed: the texts that got hearts and warm replies, with the messages around them shown faded for context
- Funniest moment, with the replies it got
- Most loved photo and a grid of photos worth keeping
- Total messages, and who sends more
- Who reaches out first, and who replies faster
- Your biggest day and busiest month
- When you text: peak hour, favorite weekday, after-midnight texts
- Longest daily streak and longest quiet spell
- Top words and most-used two- and three-word phrases, each person's signature words, top emoji
- Laughs, tapbacks, and "love you"s
- Left on read: who reads and doesn't reply for 6+ hours, the longest wait, and how fast each of you replies after reading (needs read receipts)
- Habits, you vs. them: double texts, last word, who starts and ends the day, sorrys, questions, ALL CAPS, links, edited and unsent texts
- The dictionary: the thread's own made-up words and running phrases (repeated, shared by at least two people, not in the system dictionary), with who coined each, when, how often, and the first time it was used
- The awards: Novelist, Speed Demon, Night Owl, Paparazzi, Hype Person, Double Texter, Early Bird, Ghost, Apologizer
- Year by year
- A summary card you can share as an image

## Privacy

Everything runs on your own devices. No accounts, no servers, no analytics, no network requests. Contacts are read only to turn phone numbers into names. The imported database is stored in the app's sandbox, excluded from backups, and can be deleted from the thread list menu.

## Photos

Wraps use the photos that are on the device building them. With Messages in iCloud, a Mac often keeps only a small share of a thread's photos locally (the rest download when viewed in Messages), so Text Wrapped ranks every photo and uses the best ones it can open. If the very first photo isn't available, that card says "Earliest saved photo."

## Your year in text

A story about your whole year across every thread: texts sent and received, your top people and group chats (with their photos), your #1, who's new and who you got back in touch with, your first text of the year, your biggest day, month by month, peak hour, longest streak with one person, your words and emoji, the texts of yours people loved most, your habits, and a shareable summary. It's styled after that year's iOS.

![Year in text](docs/year.jpg)

On the Mac, pick a year under **Your year in text** in the sidebar. On a paired iPhone, tap **Your year in text** (hold for earlier years) and the Mac builds it. Years are saved on the iPhone as "My 2026 in text" next to your thread wraps, so you can replay them or send them from the iMessage app.

## Picking a thread

Threads show the same photos Messages does: the contact's photo, the group photo set in Messages, or two members' photos for a group without one. Thread lists (iPhone, Mac, and the Mac's list seen from the iPhone) sort by most messages, most recent, longest running, first texted, or name. The choice is remembered.

## Drive the Mac from your iPhone

The Mac has your whole Messages history (photos included) and does the heavy lifting; the iPhone is the remote.

1. In the Mac app, click **Pair iPhone** (toolbar). It shows a QR code.
2. Scan it with the iPhone's Camera. Text Wrapped opens and pairs.
3. On the iPhone, tap **Pick a thread**. You see the Mac's threads; tap one and the Mac builds the wrap and sends it back.

Both devices need to be on the same network with Text Wrapped open on the Mac. The QR code holds a random 32-character secret that becomes a TLS pre-shared key, so only a paired iPhone can connect and everything on the wire is encrypted. After 20 failed handshakes the Mac stops listening until you reset pairing. **Reset Pairing** in the same sheet makes a new secret.

## Sharing with friends

**From Messages:** Text Wrapped has an iMessage app. In any conversation, tap **+**, then **Text Wrapped**, pick a saved wrap, and send the recap card, every card (as photos anyone can see), or the wrap file (plays as a story for friends who have Text Wrapped). iOS doesn't tell apps who a conversation is with, so you pick the wrap.

**Back to the thread:** the speech-bubble button at the top of a story opens that thread in Messages.


Every card has a share button that exports it as an image (1080×1920, story-sized) through the system share sheet: Messages, Instagram Stories, Photos, AirDrop. The last card can share the summary or every card at once.

## Send a wrap file from your Mac

The best way to use it: the Mac does the work, the phone plays the result. Pick a thread in the Mac app and click **Send to iPhone** (AirDrop, or save to iCloud Drive). That makes a small `.textwrap` file holding the finished recap and the chosen photos, downscaled. Open it on the iPhone and it plays right away; received wraps stay on the home screen to replay.

A `.textwrap` file is JSON (`WrapFile` in `App/Data/WrapArchive.swift`). It holds the recap's numbers and the handful of messages and photos the story shows, not the whole thread.

## Mac

The Mac app reads your Messages history directly, with no export step. On first launch it asks for **Full Disk Access** (System Settings → Privacy & Security → Full Disk Access → Text Wrapped), which macOS requires for anything that reads `~/Library/Messages`. It takes a private snapshot of `chat.db` with SQLite's backup API, so it never touches the live database. Pick a thread in the sidebar and use ← → or click to move through the story. ⌘R reloads.

## Wrapping on the iPhone without the Mac app

iOS doesn't let apps read Messages, so Text Wrapped reads a copy of the Messages database.

**From a Mac** with Messages in iCloud turned on:

1. Give your terminal app Full Disk Access (System Settings → Privacy & Security → Full Disk Access).
2. Run `./scripts/export-messages.sh`. It saves a consistent copy of `~/Library/Messages/chat.db` to iCloud Drive.
3. In Text Wrapped, tap **Import Messages database** and pick `chat.db`.

**From an iPhone backup:** an unencrypted Finder backup contains the same database as `sms.db` (file `3d/3d0d7e5fb2ce288813306e4d4636395e047a3d28` in the backup folder). Rename it to `sms.db`, move it to iCloud Drive, and import it.

Want to look first? Tap **Try a demo thread**.

## Building

Requires Xcode 26+ and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```bash
xcodegen generate
open TextWrapped.xcodeproj
```

Schemes: `TextWrapped` (iOS) and `TextWrappedMac` (macOS 15+). Set your own team in `project.yml` (`DEVELOPMENT_TEAM`) and change the bundle ID to run on a device. Run the tests with:

```bash
xcodebuild test -project TextWrapped.xcodeproj -scheme TextWrapped -destination 'platform=iOS Simulator,name=iPhone 17 Pro'
```

## Icon

A Liquid Glass message bubble holding a rewind clock: your messages, looked back on. `scripts/make_icon.py` draws it.

## Releasing the Mac app

`scripts/release-mac.sh` builds a universal (Intel + Apple silicon) app, signs it with Developer ID, has Apple notarize it, and packages `dist/Text-Wrapped-<version>-universal.dmg`. It needs Xcode signed in to the team account.

## How it works

- `MessagesDatabase` opens the file read-only (`immutable=1`, so WAL-mode copies work without their `-wal`/`-shm` files), lists chats, and merges iMessage and SMS threads with the same person.
- Newer macOS versions often leave `message.text` empty and store the text in `attributedBody`, a typedstream-archived `NSAttributedString`. `AttributedBodyDecoder` pulls the string out.
- `WrappedStats` computes everything in one pass over the thread. `Moments.swift` picks the memorable messages and photos: tapbacks are matched to the message they point at (`associated_message_guid`), and replies in the next few minutes count too (laughs for funny, "omg"/😍 for photos, "love you too"/🥹 for heartfelt).
- Launch with `-demoPage N` to open page N of the demo directly (handy for screenshots).

## License

MIT
