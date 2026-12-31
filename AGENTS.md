# Notes for agents

What we learned building Faro for the Garmin Fenix 8, for whoever changes it next. Setup, usage and the error table are in [README.md](README.md).

**Watch** marks things confirmed on a real Fenix 8 Solar 47 mm. **Simulator** marks things only seen in Garmin's simulator (SDK 9.3.1), which may differ on a watch.

## Rules

- This repo is public. Never commit `watch/source/Config.mc`, `watch/developer_key.der` or a `.prg`. The keys are readable inside a built app, so a `.prg` is as private as `Config.mc`. Search what you're about to push for the values in `Config.mc`.
- A build made with the real `Config.mc` sends real messages to Faro, who acts on them. Test with a copy that has dummy keys and local URLs.
- Keep `watch/developer_key.der`. Updates must be signed with the same key, and the face is signed with it too.
- `main` is messages only, with no server. Calls and their server live on the `all` branch. Don't bring them back or delete that branch unless asked.
- The app stays simple: opening it records, one press sends, and it closes itself.

## Where things are

| File | What it does |
| --- | --- |
| `watch/source/Message.mc` | One message, from opening the app until it's sent or saved |
| `Recorder.mc`, `Ogg.mc` | Record Ogg/Opus, and find where a recording can be cut |
| `Note.mc` | A message and how far it got. `Recording` is in memory, `SavedNote` is in storage |
| `Courier.mc` | The steps for one message: transcribe each piece, then tell Faro. Decides what each error means |
| `Delivery.mc` | Runs a courier while the app is open, with timers and retries |
| `SavedSender.mc` | Runs a courier in the background, while the app is closed |
| `Outbox.mc` | Saved messages in storage, and when the background service runs |
| `Services.mc` | The two web requests |
| `face/source/` | The watch face. `FaceView.mc` draws it, `FaceDelegate.mc` handles holds |

## Building

- `./watch/build.sh fenix8solar47mm` and `./face/build.sh`. Both use the strictest type check (`-l 3`); keep them passing.
- After changing the app, compile it for all five models in `watch/manifest.xml`. The face is for the Fenix 8 Solar 47 mm only, and its positions are pixels on a 260 x 260 screen.
- The face borrows its launcher icon from `watch/`, so a copy of `face/` alone doesn't compile.
- If you filter the compiler's output, keep the `ERROR` lines. The launcher icon size warning is harmless.

## Web requests

- **Send Faro's JSON as bytes you build yourself.** When `makeWebRequest` turned a Dictionary into JSON, the webhook answered 400. The simulator never showed this. (Watch)
- The webhook also answers 400 when Faro's routine is switched off, or for an empty or broken body. It checks the body before the key, so a 400 says nothing about the key.
- Uploads are cut at 64 KB without an error, so recordings go in pieces of about 48 KB. (Simulator)
- An Ogg file can be cut between any two pages, but every piece needs a copy of the first two pages. Keep pieces about equal, because AssemblyAI rejects very short audio.
- After a 429 or 503, Garmin blocks that exact URL for a while. Adding a new `#fragment` gets around it, and servers never see it. (Simulator)
- A lost connection shows up as many different codes, even 100 or 404. Only treat a code as final if it can't mean that.
- Faro ignores an `id` it has already handled, so when in doubt, send again. Every request that arrives costs one run of the routine.

## Saving and sending later

- The background service gets 64 KB of memory in total, 30 seconds per run, one run every 5 minutes at most, and no `Timer`. Code it uses needs `(:background)`, and code the glance uses needs `(:glance)`.
- That's why saved pieces are 16 KB: the service ran out of memory somewhere between 24 and 28 KB. (Simulator)
- The watch can stop the service in the middle of a request. Store progress after every step, and count an attempt before making it.
- The app and the service can run at the same time. Only the app changes the list of saved messages. The service marks a message as finished, and the app cleans up later.
- One message that always fails must not block the others.
- `onStop` also runs for the glance and the service, and it's the last chance to save a message when the app closes. An interrupted recording may not have finished, so `save()` has to handle that.
- Say "Saved for later" when there's no connection. It's not an error to the person using it.

## Watch face

- Garmin gives watch faces only a completed press-and-hold (`onPress`). Taps don't arrive, and the watch decides how long a hold takes. (Watch)
- Fingers often land a bit high, so the hold areas are much bigger than what's drawn, with a gap in the middle that does nothing. If holds still fail, check **Touch** and **Touch Lock** in the watch's settings before changing code.
- A face opens another app through a complication and `Complications.exitTo`. The app has to publish one, and the face finds it by its long label, "Talk to Faro", so change that text in both places. Look it up on every press, because reinstalling the app can change its id.
- Built-in screens work the same way: `new Complications.Id(Complications.COMPLICATION_TYPE_HEART_RATE)` opens heart rate. (Watch)
- While the watch sleeps, `onPartialUpdate` may only use a little power. It redraws just the heart rate, in a small box, and only when the number changes. Keep lines and other text out of that box.
- The button shortcuts menu on the Fenix 8 Solar 47 mm doesn't list Faro. The glance and the watch face are the quick ways in. (Watch)

## Testing

There are no automated tests in the repo. Changes were tested with copies of the app that press their own buttons, use a fake recorder, and talk to a small local server standing in for AssemblyAI and Faro.

Worth checking after a change to sending or saving:

- A normal send, short and one minute long, with every piece arriving whole.
- No phone, no internet, and a server that never answers.
- Closing the app, or opening another one, while it's still sending. Then check that the message arrives later.
- Several saved messages plus a new one, in order, with one that always fails.
- The same, with Faro opened **from the watch face**, not only directly.
- The routine switched off (400), and a recording without speech.

Traps in the simulator:

- An app opened from the watch face hangs if it calls `System.println`. It looks just like a bug in the app. Make those copies silent and check the local server's log instead.
- It sometimes ignores a launch. Check the log for a line your test copy prints before trusting a result.
- A request that never gets an answer can block later ones until you restart the simulator.
- "Unable to connect to simulator" can mean that old `monkeydo` processes are still running.
- To reach a server on `http://localhost`, turn off **Settings > Use Device HTTPS Requirements**, and turn it back on afterwards.
- **Settings > Display Mode > Always-Active** puts the watch to sleep, for testing `onPartialUpdate`.
- On a Mac, apps, their storage and the crash log (`LOGS/CIQ_LOG.YML`) are in `$TMPDIR/com.garmin.connectiq/GARMIN/APPS`. Storage survives restarts, so old test messages can affect the next test.

Garmin's simulator didn't show the 400 problem above, so a change isn't done until it has worked on a real watch.

## Copying to the watch

- The watch moves a `.prg` out of `GARMIN/Apps` once it's installed, so an empty folder is normal. To update, copy the new file there again.
- Only one program can use the watch over USB, so close OpenMTP and Garmin Express before using anything else.
- To copy without clicking, load the library inside OpenMTP (`OpenMTP.app/Contents/Resources/bin/arm64/kalam.dylib`) from Python with `ctypes`. Its functions take JSON and answer through callbacks: `Initialize`, `FetchStorages`, `Walk`, `UploadFiles`, `DownloadFiles`, `Dispose`.
- Before copying, compare the part number in `GARMIN/GarminDevice.xml` with the model you built for. Afterwards, download the file again and compare it with the build.
- If the app and the face both changed, copy both. The face needs the complication that the app publishes.
