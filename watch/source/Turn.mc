import Toybox.Communications;
import Toybox.Lang;
import Toybox.Timer;

typedef TurnListener as interface {
    //! Faro has a call turn and is working on it.
    function onWaiting() as Void;
    //! Faro has a one-way message.
    function onSent() as Void;
    //! Faro's reply as text. Speech follows when hasSpeech is true.
    function onReply(text as String, hasSpeech as Boolean) as Void;
    function onSpeech(data as ByteArray, isLast as Boolean) as Void;
    function onFailed(reason as String) as Void;
};

//! One recording's trip to Faro and back.
//!
//! Requests go out one at a time. After each response, next() works out what is
//! still missing, so a failed request is retried simply by calling next() again.
class Turn {
    private const CHUNK_BYTES = 4096;
    private const MAX_TRIES = 10;
    private const RETRY_MS = 1000;
    //! Longer than the relay ever holds a request open. See Relay.WAIT_SECONDS.
    private const ANSWER_MS = 20000;

    private var _id as String = Relay.newId();
    private var _callId as String?;
    private var _listener as TurnListener;
    private var _timer as Timer.Timer = new Timer.Timer();

    private var _audio as ByteArray = []b;
    private var _chunks as Array<ByteArray> = [] as Array<ByteArray>;
    private var _sentChunks as Number = 0;
    private var _audioEnded as Boolean = false;
    private var _finished as Boolean = false;
    private var _state as String = "uploading";
    private var _parts as Number = 0;
    private var _nextPart as Number = 0;

    private var _busy as Boolean = false;
    private var _pausing as Boolean = false;
    private var _tries as Number = 0;
    private var _over as Boolean = false;

    //! A null callId makes this a one-way message.
    function initialize(callId as String?, listener as TurnListener) {
        _callId = callId;
        _listener = listener;
    }

    function addAudio(data as ByteArray) as Void {
        _audio.addAll(data);
        while (_audio.size() >= CHUNK_BYTES) {
            _chunks.add(_audio.slice(0, CHUNK_BYTES));
            _audio = _audio.slice(CHUNK_BYTES, null);
        }
        next();
    }

    function endAudio() as Void {
        if (_audio.size() > 0) {
            _chunks.add(_audio);
            _audio = []b;
        }
        _audioEnded = true;
        if (_chunks.size() == 0 && _sentChunks == 0) {
            fail("Nothing was recorded");
        }
        next();
    }

    function cancel() as Void {
        _over = true;
        _timer.stop();
        if (_busy) {
            // Requests queue up on the watch, so a leftover one would delay the next recording.
            Communications.cancelAllRequests();
        }
    }

    function fail(reason as String) as Void {
        if (!_over) {
            cancel();
            _listener.onFailed(reason);
        }
    }

    function next() as Void {
        if (_over || _busy || _pausing) {
            return;
        }
        if (_chunks.size() > 0) {
            await();
            Relay.sendChunk(_id, _sentChunks, _chunks[0], method(:onChunkSent));
        } else if (!_audioEnded) {
            return; // more audio is coming
        } else if (!_finished) {
            await();
            Relay.finish(_id, _sentChunks, _callId, method(:onStatus));
        } else if (!_state.equals("ready")) {
            await();
            Relay.look(_id, _state, method(:onStatus));
        } else if (_nextPart < _parts) {
            await();
            Relay.getSpeech(_id, _nextPart, method(:onSpeechPart));
        } else {
            _over = true;
        }
    }

    function onChunkSent(code as Number, data as RelayData) as Void {
        if (succeeded(code)) {
            _sentChunks++;
            _chunks = _chunks.slice(1, null);
            next();
        }
    }

    function onStatus(code as Number, data as RelayData) as Void {
        if (!succeeded(code)) {
            return;
        }
        if (!(data instanceof Dictionary) || !(data["state"] instanceof String)) {
            fail("Unexpected answer from relay");
            return;
        }
        _finished = true;
        var state = data["state"] as String;
        if (!state.equals(_state)) {
            _state = state;
            if (state.equals("waiting")) {
                _listener.onWaiting();
            } else if (state.equals("sent")) {
                _over = true;
                _listener.onSent();
            } else if (state.equals("ready")) {
                _parts = data["parts"] as Number;
                _listener.onReply(data["reply"] as String, _parts > 0);
            } else if (state.equals("failed")) {
                fail(data["error"] as String);
            }
        }
        next();
    }

    function onSpeechPart(code as Number, data as RelayData) as Void {
        if (!succeeded(code)) {
            return;
        }
        if (!(data instanceof ByteArray)) {
            fail("Unexpected answer from relay");
            return;
        }
        _nextPart++;
        _listener.onSpeech(data, _nextPart == _parts);
        next();
    }

    function onRetry() as Void {
        _pausing = false;
        next();
    }

    //! The watch can lose a request without ever reporting back.
    function onNoAnswer() as Void {
        Communications.cancelAllRequests();
        succeeded(Communications.NETWORK_REQUEST_TIMED_OUT);
    }

    private function await() as Void {
        _busy = true;
        _timer.start(method(:onNoAnswer), ANSWER_MS, false);
    }

    //! Handles the outcome every request shares. Returns true when its data can be used.
    private function succeeded(code as Number) as Boolean {
        if (_over || !_busy) {
            return false; // the answer to a cancelled request
        }
        _busy = false;
        _timer.stop();
        if (code == 200) {
            _tries = 0;
            return true;
        }
        _tries++;
        // Garmin's own errors are zero or negative. All of them can be a passing loss of signal.
        var isTemporary = code <= 0 || code >= 500;
        if (isTemporary && _tries < MAX_TRIES) {
            _pausing = true;
            _timer.start(method(:onRetry), RETRY_MS, false);
        } else if (code == 401) {
            fail("Relay refused the token");
        } else if (code == -104) {
            fail("Phone not connected");
        } else {
            fail("Connection problem (" + code + ")");
        }
        return false;
    }
}
