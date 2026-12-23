# MidgarBoard

What a bug board does behind its screens. It builds on Linux, so its tests run there. `MidgarBoardUI` draws it; an app talks to `MidgarBugBoard` in that module and rarely needs this one.

`MidgarBoardModel` is the one object: every screen of an app observes the same one.

- **Nothing written is lost.** Words are kept as they are typed. A message sent without a connection waits on the device and goes out when there is one, across launches, in order, each once: the device gives every message its id, so a repeated one counts once. What the board refuses for good stays visible with the reason and can begin a new conversation.
- **Nobody is asked for what the app knows.** `MidgarBoardContext` holds the facts that go along: the app's version and source, the system, the kind of device, the language, the text size, the accessibility features in use, the kind of connection, Low Power Mode, what was bought and the number of the crash the person came from. It says what kind of device it is and how it is set up, never which one or whose. A Kids Category app sends the version, the source and the system only.
- **The device reads first.** Where Apple Intelligence can (iOS, macOS and visionOS 26), `MidgarBoardReader` gives a report its title, summary and kind and translates my answers, and nothing leaves the device for it. It is the only reader for someone who said no to the helper.
- **Pictures** are drawn anew at a size that is sharp enough to read, so where and when they were taken stays behind. Waiting ones lie beside the record; cached ones are kept for thirty days and forty megabytes at most, the longest unseen going first, cleaned when the board starts and every hour.
- **It opens with something on it.** One small state file keeps the last answers of the service, bounded in number and size.
- **It listens while a conversation is open.** `MidgarBoardModel+Live` holds a `MidgarSocket` to the board, over which answers, reactions and my typing arrive at once. A line that broke is tried again after 2, 5, 15 and then every 60 seconds.
- **It asks seldom.** Without a line, a conversation on screen is looked at every two seconds while the helper writes, every thirty while the exchange is fresh, else when the person comes back. There is no push.
- **It speaks up seldom.** `MidgarBoardNudges` decides when a screenshot may be followed by a question, and `news` is what a banner should say, once.
- **A deleted Midgar ID takes everything along:** the record, what waits and the cached pictures.

The service's vocabulary is open: a word this version does not know reads as `unknown`, so the service can learn new ones without breaking the apps people have.

`swift test --filter MidgarBoardTests` runs 110 or so tests against a board that lives in memory (`BoardWorld`), with its clock, connection, App Store and service in the test's hands.
