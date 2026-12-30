import Toybox.Communications;
import Toybox.Lang;
import Toybox.PersistedContent;
import Toybox.StringUtil;
import Toybox.System;
import Toybox.Time;
import Toybox.Time.Gregorian;

typedef ResponseData as Dictionary or String or PersistedContent.Iterator or ByteArray or Null;
typedef ResponseCallback as Method(code as Number, data as ResponseData) as Void;

//! The two web services a message goes through.
(:background)
module Services {
    const TRANSCRIBE_URL = "https://sync.assemblyai.com/v1/transcribe";
    const BOUNDARY = "faro-watch-recording";

    //! After a 429 or 503, Garmin stops passing on requests to that same URL for a while. It repeats
    //! the error or, in the simulator, sometimes never answers. A new fragment makes the URL look
    //! different, and servers never see fragments.
    var useFreshUrls as Boolean = false;

    //! Makes a recording ready to upload, so the background service needn't hold two copies of it.
    function wrapAudio(ogg as ByteArray) as ByteArray {
        var upload = toBytes("--" + BOUNDARY + "\r\n"
            + "Content-Disposition: form-data; name=\"audio\"; filename=\"message.ogg\"\r\n"
            + "Content-Type: audio/ogg\r\n\r\n");
        upload.addAll(ogg);
        upload.addAll(toBytes("\r\n--" + BOUNDARY + "--\r\n"));
        return upload;
    }

    function transcribe(upload as ByteArray, callback as ResponseCallback) as Void {
        Communications.makeWebRequest(maybeFresh(TRANSCRIBE_URL), null, {
            :method => Communications.HTTP_REQUEST_METHOD_POST,
            :headers => {
                "Authorization" => Config.ASSEMBLYAI_API_KEY,
                "X-AAI-Model" => "universal-3-6-pro",
                "Content-Type" => "multipart/form-data; boundary=" + BOUNDARY
            },
            :body => upload,
            :responseType => Communications.HTTP_RESPONSE_CONTENT_TYPE_JSON
        }, callback);
    }

    //! Starts a run of Faro's webhook routine. The id lets Faro spot a message sent twice.
    function tellFaro(note as Note, callback as ResponseCallback) as Void {
        // Built by hand because the webhook answered 400 to a real Fenix 8 when Garmin made the JSON.
        // The simulator doesn't show that problem.
        var body = "{\"source\":\"garmin-watch\",\"id\":\"" + note.id
            + "\",\"recorded_at\":\"" + utc(note.recordedAt) + "\",\"said\":\"" + escapeJson(note.text) + "\"}";
        Communications.makeWebRequest(maybeFresh(Config.FARO_WEBHOOK_URL), null, {
            :method => Communications.HTTP_REQUEST_METHOD_POST,
            :headers => {
                "Authorization" => "Bearer " + Config.FARO_WEBHOOK_KEY,
                "Content-Type" => "application/json"
            },
            :body => toBytes(body),
            :responseType => Communications.HTTP_RESPONSE_CONTENT_TYPE_JSON
        }, callback);
    }

    //! Such as 2026-12-28T17:05:09Z.
    function utc(time as Number) as String {
        var at = Gregorian.utcInfo(new Time.Moment(time), Time.FORMAT_SHORT);
        return Lang.format("$1$-$2$-$3$T$4$:$5$:$6$Z", [at.year, (at.month as Number).format("%02d"), at.day.format("%02d"),
            at.hour.format("%02d"), at.min.format("%02d"), at.sec.format("%02d")]);
    }

    //! Makes text safe between JSON quotes. Anything but plain ASCII becomes a \u code.
    function escapeJson(text as String) as String {
        var escaped = "";
        var chars = text.toCharArray();
        for (var i = 0; i < chars.size(); i++) {
            var code = chars[i].toNumber();
            if (code > 0xFFFF) {
                code -= 0x10000;
                escaped += "\\u" + (0xD800 + (code >> 10)).format("%04x") + "\\u" + (0xDC00 + (code & 0x3FF)).format("%04x");
            } else if (code < 0x20 || code > 0x7E || code == 0x22 || code == 0x5C) {
                escaped += "\\u" + code.format("%04x");
            } else {
                escaped += chars[i];
            }
        }
        return escaped;
    }

    function maybeFresh(url as String) as String {
        return useFreshUrls ? url + "#" + System.getTimer() : url;
    }

    function toBytes(text as String) as ByteArray {
        return StringUtil.convertEncodedString(text, {
            :fromRepresentation => StringUtil.REPRESENTATION_STRING_PLAIN_TEXT,
            :toRepresentation => StringUtil.REPRESENTATION_BYTE_ARRAY,
            :encoding => StringUtil.CHAR_ENCODING_UTF8
        }) as ByteArray;
    }
}
