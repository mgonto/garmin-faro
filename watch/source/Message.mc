import Toybox.Attention;
import Toybox.Lang;
import Toybox.Timer;
import Toybox.WatchUi;

enum Phase {
    PHASE_LISTENING,
    PHASE_SENDING,
    PHASE_SENT,
    PHASE_SAVED,
    PHASE_FAILED
}

//! One voice message, from opening the app until Faro has it or it's saved for later.
class Message {
    private const MAX_SECONDS = 60;
    //! Sending is slow by now, so saving it for later becomes a choice.
    private const SLOW_SECONDS = 5;
    private const CLOSE_MS = 1500;
    private const CLOSE_SAVED_MS = 3000;

    private var _recorder as Recorder?;
    //! Null once there's nothing left to send.
    private var _recording as Recording?;
    private var _delivery as Delivery?;
    //! Older notes that go first, so Faro hears everything in order.
    private var _older as Array<String> = [];
    private var _olderNote as SavedNote?;
    private var _skipped as Boolean = false;
    private var _clock as Timer.Timer = new Timer.Timer();

    private var _phase as Phase = PHASE_LISTENING;
    private var _seconds as Number = 0;
    private var _problem as String = "";
    private var _canResend as Boolean = false;

    function getPhase() as Phase {
        return _phase;
    }

    //! How long it has been listening or sending.
    function getSeconds() as Number {
        return _seconds;
    }

    function getOlderCount() as Number {
        return _older.size();
    }

    function getProblem() as String {
        return _problem;
    }

    function canResend() as Boolean {
        return _canResend;
    }

    function canSave() as Boolean {
        return _phase == PHASE_SENDING && _seconds >= SLOW_SECONDS;
    }

    function record() as Void {
        var recorder = new Recorder(self);
        _recorder = recorder;
        _recording = new Recording();
        if (!recorder.start()) {
            onRecordingFailed("Can't use the microphone");
            return;
        }
        buzz();
        show(PHASE_LISTENING);
    }

    //! START or a tap: whatever makes sense right now.
    function press() as Void {
        if (_phase == PHASE_LISTENING) {
            // The press that opened the app may still be under way, and must not end the recording.
            if (_seconds > 0) {
                stopRecording();
            }
        } else if (canSave()) {
            save();
        } else if (_phase == PHASE_FAILED && _canResend) {
            send();
        } else if (_phase == PHASE_FAILED) {
            record();
        }
    }

    //! Drops the message, whatever stage it's in. Notes saved earlier stay.
    function cancel() as Void {
        _clock.stop();
        _recording = null;
        stopDelivery();
        var recorder = _recorder;
        if (recorder != null) {
            recorder.stop();
        }
    }

    //! The app is closing. If the user didn't choose to drop the message, keep it.
    function close() as Void {
        var recording = _recording;
        if (recording != null && (_phase == PHASE_SENDING || (_phase == PHASE_FAILED && _canResend))) {
            stopDelivery();
            recording.save();
        }
    }

    function onSecond() as Void {
        _seconds++;
        if (_phase == PHASE_LISTENING && _seconds >= MAX_SECONDS) {
            stopRecording();
        }
        WatchUi.requestUpdate();
    }

    function onAudio(data as ByteArray) as Void {
        var recording = _recording;
        if (recording != null) {
            recording.add(data);
        }
    }

    function onRecorded() as Void {
        var recording = _recording;
        if (recording != null) {
            recording.end();
            send();
        }
    }

    function onRecordingFailed(reason as String) as Void {
        if (_recording != null) {
            fail(reason, false);
        }
    }

    function onDelivery(outcome as Outcome, reason as String) as Void {
        var olderNote = _olderNote;
        if (outcome == HELD_UP && (olderNote == null || !olderNote.isStuck() || _skipped)) {
            save();
        } else if (olderNote != null) {
            if (outcome == HELD_UP) {
                _skipped = true; // the trouble may be with that one note
            } else if (outcome != REFUSED) {
                olderNote.finish();
            }
            if (outcome == UNUSABLE) {
                Outbox.notify("Saved message not sent", reason);
            }
            _older = _older.slice(1, null);
            sendNext();
        } else if (outcome == DELIVERED) {
            _recording = null;
            buzz();
            show(PHASE_SENT);
            _clock.start(method(:leave), CLOSE_MS, false);
        } else {
            fail(reason, outcome == REFUSED);
        }
    }

    function leave() as Void {
        WatchUi.popView(WatchUi.SLIDE_IMMEDIATE);
    }

    private function stopRecording() as Void {
        show(PHASE_SENDING);
        var recorder = _recorder;
        if (recorder != null) {
            recorder.stop();
        }
    }

    private function send() as Void {
        show(PHASE_SENDING);
        _skipped = false;
        // If the service is at work, it's sending the older ones already.
        _older = Outbox.isServiceRunning() ? [] as Array<String> : Outbox.waiting();
        sendNext();
    }

    private function sendNext() as Void {
        _olderNote = null;
        while (_olderNote == null && _older.size() > 0) {
            _olderNote = Outbox.open(_older[0]);
            if (_olderNote == null) {
                _older = _older.slice(1, null);
            }
        }
        var note = _olderNote != null ? _olderNote : _recording;
        if (note != null) {
            var delivery = new Delivery(self, note);
            _delivery = delivery;
            delivery.send();
        }
        WatchUi.requestUpdate();
    }

    private function stopDelivery() as Void {
        var delivery = _delivery;
        _delivery = null;
        if (delivery != null) {
            delivery.cancel();
        }
    }

    private function save() as Void {
        stopDelivery();
        var recording = _recording;
        if (recording == null) {
            return;
        }
        if (recording.save()) {
            _recording = null;
            buzz();
            show(PHASE_SAVED);
            _clock.start(method(:leave), CLOSE_SAVED_MS, false);
        } else {
            fail("Can't reach Faro, and there's no room to save this", true);
        }
    }

    private function fail(reason as String, canResend as Boolean) as Void {
        _problem = reason;
        _canResend = canResend;
        buzz();
        show(PHASE_FAILED);
    }

    private function show(phase as Phase) as Void {
        _phase = phase;
        _seconds = 0;
        _clock.stop();
        if (phase == PHASE_LISTENING || phase == PHASE_SENDING) {
            _clock.start(method(:onSecond), 1000, true);
        }
        WatchUi.requestUpdate();
    }

    private function buzz() as Void {
        Attention.vibrate([new Attention.VibeProfile(50, 200)]);
    }
}
