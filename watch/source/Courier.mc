import Toybox.Communications;
import Toybox.Lang;

(:background)
enum Outcome {
    DELIVERED,
    //! No connection, or a service is busy. The same note can go through later.
    HELD_UP,
    //! Someone has to fix something first, such as a key.
    REFUSED,
    //! This recording can never be sent.
    UNUSABLE
}

typedef CourierListener as interface {
    function onAsking(note as Note) as Void;
    function onOutcome(outcome as Outcome, reason as String, code as Number) as Void;
};

//! Takes one note to Faro: AssemblyAI turns it into text, then the text goes to Faro's webhook.
//!
//! The note remembers how far it got, so calling next() after a failure continues from the failed step.
//! There are no timers here, because the background service can't use them.
(:background)
class Courier {
    private var _listener as CourierListener;
    private var _note as Note;
    private var _busy as Boolean = false;

    function initialize(listener as CourierListener, note as Note) {
        _listener = listener;
        _note = note;
    }

    function next() as Void {
        var upload = _note.nextUpload();
        if (upload != null) {
            ask();
            Services.transcribe(upload, method(:onTranscribed));
        } else if (_note.text.length() == 0) {
            _listener.onOutcome(UNUSABLE, "Didn't catch that", 0);
        } else {
            ask();
            Services.tellFaro(_note, method(:onFaroAnswered));
        }
    }

    //! Drops the request under way. Returns false if there is none.
    function stop() as Boolean {
        var stopped = _busy;
        _busy = false;
        if (stopped) {
            Communications.cancelAllRequests();
        }
        return stopped;
    }

    function onTranscribed(code as Number, data as ResponseData) as Void {
        if (!isAwaited()) {
            return;
        }
        if (code == 200 && data instanceof Dictionary && data["text"] instanceof String) {
            _note.onHeard(data["text"] as String);
            next();
        } else if (code == 413 || code == Communications.BLE_REQUEST_TOO_LARGE) {
            _listener.onOutcome(UNUSABLE, "Message is too long", code);
        } else if (code == 400 || code == 415) {
            _listener.onOutcome(UNUSABLE, "Couldn't transcribe (" + code + ")", code);
        } else if (code == 401 || code == 403) {
            _listener.onOutcome(REFUSED, "AssemblyAI refused the key", code);
        } else {
            holdUp("Couldn't transcribe (" + code + ")", code);
        }
    }

    function onFaroAnswered(code as Number, data as ResponseData) as Void {
        if (!isAwaited()) {
            return;
        }
        if (code == 200) {
            _listener.onOutcome(DELIVERED, "", code);
        } else if (code == 401 || code == 403) {
            _listener.onOutcome(REFUSED, "Faro's webhook refused the key", code);
        } else if (code == 400) {
            // Turned down for certain. A switched-off routine does this.
            _listener.onOutcome(REFUSED, "Faro turned it down (400). Is its routine on?", code);
        } else if (_note.isStuck() && code != Communications.BLE_CONNECTION_UNAVAILABLE) {
            // Maybe only the answers got lost. Every request that arrives costs a run of Faro's
            // routine, so slow down.
            _listener.onOutcome(REFUSED, "Faro may not have it (" + code + ")", code);
        } else {
            // A lost connection shows up as many codes, even 100 or 404.
            holdUp("Couldn't reach Faro (" + code + ")", code);
        }
    }

    private function ask() as Void {
        _busy = true;
        _note.onAsking();
        _listener.onAsking(_note);
    }

    private function holdUp(reason as String, code as Number) as Void {
        if (code == Communications.BLE_CONNECTION_UNAVAILABLE) {
            _note.onNoPhone();
        }
        _listener.onOutcome(HELD_UP, reason, code);
    }

    //! True when the service itself asks to come back later.
    static function isBusy(code as Number) as Boolean {
        return code == 429 || code >= 500;
    }

    //! False for the leftover answer to a cancelled request.
    private function isAwaited() as Boolean {
        var awaited = _busy;
        _busy = false;
        return awaited;
    }
}
