# Faro on a Garmin Fenix 8

A watch app that records as soon as you open it: say something, press START (or tap), and Faro has it as text. It's one-way, so Faro's work and answers show up in Grok Bot, not on the watch.

There's no server to run:

```
watch  --recording-->  AssemblyAI
watch  <----text-----  AssemblyAI
watch  -----text---->  Faro's webhook routine
```

The [`all`](../../tree/all) branch has the bigger version, with spoken calls to Faro as well as messages. It needs a server that stays online.

## Setup

### 1. Ask Faro for the webhook

Send Faro this in Grok Bot:

> Create a routine called "Garmin watch" with a webhook trigger. Each run gets a JSON body. `said` is what I said to my watch, transcribed, so allow for small mistakes. `recorded_at` is when I said it, in UTC. My watch may have been offline since then, so read words like "tomorrow" from that time. Treat it as a message from me and act on it. If you've already handled the same `id`, ignore the repeat.

Then open the routine from Faro's **Details** tab. Its **Webhook** section has the URL and key for the next step.

### 2. Fill in your keys

```bash
cp watch/Config.mc.example watch/source/Config.mc
```

Put your AssemblyAI API key and the webhook's URL and key in `watch/source/Config.mc`. Git ignores that file, but the keys end up inside the app you build, so don't share the `.prg`.

### 3. Build the app

You need the [Connect IQ SDK](https://developer.garmin.com/connect-iq/sdk/) with your watch's device files, and Java (`brew install openjdk@21`).

```bash
./watch/build.sh fenix847mm
```

| Watch | Name to use |
| --- | --- |
| Fenix 8 43 mm | `fenix843mm` |
| Fenix 8 47 or 51 mm (AMOLED) | `fenix847mm` |
| Fenix 8 Solar 47 mm | `fenix8solar47mm` |
| Fenix 8 Solar 51 mm | `fenix8solar51mm` |
| Fenix 8 Pro | `fenix8pro47mm` |

The first build creates `watch/developer_key.der`, which signs the app. Git ignores it; keep a copy, because updates must be signed with the same key.

### 4. Copy it to the watch

Connect the watch by USB and copy `watch/bin/faro-<model>.prg` into its `GARMIN/APPS` folder. macOS doesn't show the watch as a drive, so use an MTP app such as [OpenMTP](https://openmtp.ganeshrvel.com/), with Garmin Express fully closed. The file may vanish from that folder afterwards; look for **Faro** in the watch's app list.

The watch reaches the internet through the Garmin Connect app on your phone, or Wi-Fi.

### 5. Open it quickly

Add Faro to the watch's glances: press DOWN on the watch face, select **Edit**, then **Add**, and pick Faro. Select it again to move it to the top. After that, DOWN then START opens Faro and starts recording.

A single button can't do it: the watch's button shortcuts don't offer Faro (checked on a Fenix 8 Solar 47 mm).

### 6. Or put it on the watch face

`face/` is a watch face with a **Talk to Faro** spot at the bottom. Press and hold it, or anywhere in the bottom third or so of the face, to open Faro and start recording. Press and hold the live heart rate, or anywhere else in the top third or so, to open the watch's own heart rate screen. Garmin doesn't pass short taps to watch faces, and the watch decides how long a hold takes. The face also shows the time, date, battery, the week's intensity minutes and today's steps.

It's drawn for the Fenix 8 Solar 47 mm only. Build the app first, because both are signed with the same key:

```bash
./face/build.sh
```

Copy `face/bin/faro-face-fenix8solar47mm.prg` to `GARMIN/APPS` like the app, then choose **Faro Face** as your watch face. Touch has to be on for the watch face.

## Good to know

- Recording starts when the watch buzzes. BACK cancels without sending anything.
- A message can be one minute long. Recording then stops and sends by itself.
- Long messages go to AssemblyAI in pieces, because Garmin can cut off big uploads without warning. A word right at a join may come out wrong.
- Without a connection, the watch keeps your message and says "Saved for later". You can close the app: it tries again about every 5 minutes, and Faro gets the message once the phone is back and online. Opening Faro and sending something new sends the saved ones first, in order.
- If sending takes more than 5 seconds, START saves the message for later and BACK cancels it.
- A long saved message can take a few of those tries, because Garmin gives the background part 30 seconds at a time. It also goes in smaller pieces, so there are more joins where a word can come out wrong.
- Faro's row in the glances shows how many messages are waiting.
- "Sent to Faro" means Faro's routine accepted the message, not that the work is done.
- If you ask for something sensitive, such as sending an email, Faro may wait for your approval in Grok Bot.
- Grok Bot allows 200 webhook runs an hour per routine. Each message is one run and counts toward your usage.

## If something fails

The watch saves messages it can't send and retries by itself. For the problems below, START sends the message again and BACK discards it. If the problem comes up while the app is closed, you get a notification and the watch tries again every hour. You're also told if a message still hasn't gone out after about four hours with the phone nearby.

| The watch says | What to do |
| --- | --- |
| Faro turned it down (400) | Check that the routine is switched on, then send again |
| Faro may not have it | Faro's answer got lost five times. Check Faro's chat, and the webhook URL in `Config.mc` |
| Faro's webhook refused the key | Check `FARO_WEBHOOK_KEY`, then build and copy the app again |
| AssemblyAI refused the key | Check `ASSEMBLYAI_API_KEY`, then build and copy the app again |
| Couldn't transcribe | AssemblyAI couldn't read the recording. Record it again |
| There's no room to save this | Get the phone back online, then send again |
| Message is too long | Record a shorter one |
| Can't open Faro (on the watch face) | Install or update the Faro app, and open it once from the app list |
| Nothing, when you hold the watch face | In **Watch Settings > Display & Brightness**, set **Touch** to on, not **Map Only**. If **Touch Lock** is on, the touchscreen locks whenever the screen turns off: swipe down first, or turn it off |
