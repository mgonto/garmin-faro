# Faro on a Garmin Fenix 8

A watch app with two buttons:

- **Message** (START, or tap the top half): record, press START again to send. Faro gets it as text. Nothing comes back.
- **Call Faro** (DOWN, or tap the bottom half): say something and press START. Faro's answer is shown and read aloud, then it's your turn again. BACK hangs up.

Every sentence in a call is a full Faro run, so expect a pause before each answer.

## How it works

```
watch  --recording-->  relay  --text-->   Faro's webhook routine
watch  <---speech----  relay  <--text---  Faro calls reply_to_watch (calls only)
```

Grok Bot has no public voice API, so the relay in `server/` sits in between. AssemblyAI turns your voice into text and Faro's text into speech.

## Setup

### 1. Put the relay online

It needs a public `https://` address with a valid certificate, Node 24 or later, and ffmpeg. `server/Dockerfile` has both, so any host that keeps one container running will do. Run a single copy: calls in progress are kept in memory.

To try it from this Mac first, start the relay (step 4) and open a tunnel in another terminal. The watch only works while the Mac is awake and the tunnel is open.

```bash
ngrok http 8787
```

### 2. Ask Faro for the webhook

Send Faro this in Grok Bot:

> Create a routine called "Garmin watch" with a webhook trigger. Each run gets a JSON body. `said` is what I said to my watch, transcribed, so allow for small mistakes.
>
> If `kind` is "message", treat `said` as a message from me and act on it. Don't call reply_to_watch.
>
> If `kind` is "call", I'm waiting on the line. `conversation` has what we already said in this call. Answer by calling reply_to_watch exactly once, with the `turn_id` from the body and one to three short spoken sentences in the language I spoke. If the work will take more than a minute, first reply with what you're about to do, then do it and leave the result in this chat.

Then open the routine from Faro's **Details** tab. Its **Webhook** section has the URL and key for step 4.

### 3. Connect Faro to the relay

In the Grok Bot desktop app, go to **Connect apps**, then **Add a custom connector**:

- **Name**: Garmin watch
- **Type**: Remote HTTPS
- **Server URL**: `https://<your relay>/mcp`
- **HTTP headers**: `Authorization` = `Bearer <MCP_TOKEN>` (you make this token in step 4)

The relay must be running when you add it. Then in **Settings → General → Bot → Custom rules**, add "reply to my Garmin watch with reply_to_watch" as **Allow automatically**. Without it, a call can stall on an approval card you can't see from the watch.

### 4. Fill in the relay's settings

```bash
cp server/.env.example server/.env
```

Fill in `server/.env`; the comments say where each value comes from. If you speak more than one language, set `SPOKEN_LANGUAGES`, for example `en,es`. On a host, set the same names as environment variables instead.

```bash
npm start --prefix server
```

### 5. Build the app and copy it to the watch

```bash
cp watch/Config.mc.example watch/source/Config.mc
```

Put your relay's address and `WATCH_TOKEN` in `watch/source/Config.mc`, then build for your model:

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

Connect the watch by USB and copy `watch/bin/faro-<model>.prg` into its `GARMIN/APPS` folder. macOS doesn't show the watch as a drive, so use an MTP app such as [OpenMTP](https://openmtp.ganeshrvel.com/), with Garmin Express fully closed. The file may vanish from that folder afterwards; look for **Faro** in the watch's app list.

The watch reaches the internet through the Garmin Connect app on your phone, or Wi-Fi.

## Limits

- A message can be 2 minutes long and one turn in a call 1 minute. Recording then stops and sends by itself.
- Faro has 3 minutes to answer in a call (`REPLY_TIMEOUT_SECONDS`).
- Grok Bot allows 200 webhook runs an hour per routine, and every message or call turn is one run that counts toward your usage.
- The app must stay open while you record or wait.
- If you ask for something sensitive, such as sending an email, Faro may wait for your approval in Grok Bot.

## If something fails

| The watch says | Check |
| --- | --- |
| Relay refused the token | `WATCH_TOKEN` differs between the relay and `Config.mc` |
| Phone not connected | Bluetooth, and Garmin Connect running on the phone |
| Connection problem (-1001) | `RELAY_URL` must start with `https://` |
| Connection problem (any other number) | Open `https://<your relay>/health`; it should say `{"ok":true}` |
| Faro didn't answer in time | The routine's run history, and the rule from step 3 |
| Couldn't reach Faro | `FARO_WEBHOOK_URL` and `FARO_WEBHOOK_KEY`, and that the routine isn't paused |

## Development

```bash
npm test --prefix server
```

The tests need ffmpeg and use stand-ins for AssemblyAI and Grok Bot.
