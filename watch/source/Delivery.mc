import Toybox.Communications;
import Toybox.Cryptography;
import Toybox.Lang;
import Toybox.StringUtil;
import Toybox.Timer;

typedef DeliveryListener as interface {
    function onDelivered() as Void;
    //! canResend is false when sending the same recording again can't help.
    function onUndelivered(reason as String, canResend as Boolean) as Void;
};

//! Gets one recording to Faro: AssemblyAI turns it into text, then the text goes to Faro's webhook.
//!
//! It remembers how far it got, so calling send() after a failure continues from the failed step.
class Delivery {
    //! Garmin's simulator cuts uploads at 64 KB without an error, so longer recordings go in pieces.
    private const PIECE_BYTES = 48000;
    private const MAX_TRIES = 5;
    //! Doubles with every try: 1, 2, 4, then 8 seconds.
    private const RETRY_MS = 1000;
    //! Uploading over Bluetooth is slow, and AssemblyAI may take 30 seconds.
    private const TRANSCRIBE_MS = 90000;
    private const FARO_MS = 30000;

    private var _listener as DeliveryListener;
    private var _id as String;
    private var _recording as ByteArray = []b;
    private var _cuts as Array<Number> = [];
    private var _piece as Number = 0;
    private var _text as String = "";

    private var _timer as Timer.Timer = new Timer.Timer();
    private var _busy as Boolean = false;
    private var _tries as Number = 0;

    function initialize(listener as DeliveryListener) {
        _listener = listener;
        _id = StringUtil.convertEncodedString(Cryptography.randomBytes(16), {
            :fromRepresentation => StringUtil.REPRESENTATION_BYTE_ARRAY,
            :toRepresentation => StringUtil.REPRESENTATION_STRING_HEX
        }) as String;
    }

    function addAudio(data as ByteArray) as Void {
        _recording.addAll(data);
    }

    function endAudio() as Void {
        _cuts = Ogg.cuts(_recording, PIECE_BYTES);
    }

    function send() as Void {
        _tries = 0;
        next();
    }

    function cancel() as Void {
        _timer.stop();
        if (_busy) {
            _busy = false;
            Communications.cancelAllRequests();
        }
    }

    function next() as Void {
        _busy = true;
        _tries++;
        if (_piece < _cuts.size() - 1) {
            var ogg = _recording.slice(0, Ogg.headerEnd(_recording));
            ogg.addAll(_recording.slice(_cuts[_piece], _cuts[_piece + 1]));
            _timer.start(method(:onNoTranscript), TRANSCRIBE_MS, false);
            Services.transcribe(ogg, method(:onTranscribed));
        } else if (_text.length() == 0) {
            _busy = false;
            _listener.onUndelivered("Didn't catch that", false);
        } else {
            _timer.start(method(:onNoWordFromFaro), FARO_MS, false);
            Services.tellFaro(_id, _text, method(:onFaroAnswered));
        }
    }

    function onTranscribed(code as Number, data as ResponseData) as Void {
        if (!isAwaited()) {
            return;
        }
        if (code == 200 && data instanceof Dictionary && data["text"] instanceof String) {
            var text = data["text"] as String;
            if (text.length() > 0) {
                _text += (_text.length() > 0 ? " " : "") + text;
            }
            _piece++;
            send();
        } else if (code == 401) {
            _listener.onUndelivered("AssemblyAI refused the key", true);
        } else if (code == Communications.BLE_REQUEST_TOO_LARGE || code == 413) {
            _listener.onUndelivered("Message is too long", false);
        } else if (code <= 0 || code == 429 || code >= 500) {
            // Transcribing twice is harmless, so any passing problem is worth another try.
            retryOrGiveUp("Couldn't transcribe (" + code + ")");
        } else {
            _listener.onUndelivered("Couldn't transcribe (" + code + ")", false);
        }
    }

    function onFaroAnswered(code as Number, data as ResponseData) as Void {
        if (!isAwaited()) {
            return;
        }
        if (code == 200) {
            _listener.onDelivered();
        } else if (code == Communications.BLE_CONNECTION_UNAVAILABLE || code == Communications.BLE_QUEUE_FULL
                || code == 429 || code >= 500) {
            retryOrGiveUp("Couldn't reach Faro (" + code + ")");
        } else if (code == 401 || code == 403) {
            _listener.onUndelivered("Faro's webhook refused the key", true);
        } else if (code == 400) {
            // Turned down for certain. A switched-off routine does this.
            _listener.onUndelivered("Faro turned it down (400). Is its routine on?", true);
        } else {
            // The request may have arrived with only the answer lost, which can even show up as
            // a 404. Faro could act on a second copy, so sending again is left to the user.
            _listener.onUndelivered("Faro may not have it (" + code + ")", true);
        }
    }

    //! The watch can lose a request without ever reporting back.
    function onNoTranscript() as Void {
        Communications.cancelAllRequests();
        onTranscribed(Communications.NETWORK_REQUEST_TIMED_OUT, null);
    }

    function onNoWordFromFaro() as Void {
        Communications.cancelAllRequests();
        onFaroAnswered(Communications.NETWORK_REQUEST_TIMED_OUT, null);
    }

    //! False for the leftover answer to a cancelled request.
    private function isAwaited() as Boolean {
        var awaited = _busy;
        _busy = false;
        if (awaited) {
            _timer.stop();
        }
        return awaited;
    }

    private function retryOrGiveUp(reason as String) as Void {
        Services.useFreshUrls = true;
        if (_tries < MAX_TRIES) {
            _timer.start(method(:next), RETRY_MS << (_tries - 1), false);
        } else {
            _listener.onUndelivered(reason, true);
        }
    }
}
