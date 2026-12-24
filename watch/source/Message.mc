import Toybox.Attention;
import Toybox.Lang;
import Toybox.Timer;
import Toybox.WatchUi;

enum Phase {
    PHASE_LISTENING,
    PHASE_SENDING,
    PHASE_SENT,
    PHASE_FAILED
}

//! One voice message, from opening the app until Faro has it.
class Message {
    private const MAX_SECONDS = 60;
    private const CLOSE_MS = 1500;

    private var _recorder as Recorder?;
    private var _delivery as Delivery?;
    private var _clock as Timer.Timer = new Timer.Timer();

    private var _phase as Phase = PHASE_LISTENING;
    private var _seconds as Number = 0;
    private var _problem as String = "";
    private var _canResend as Boolean = false;

    function getPhase() as Phase {
        return _phase;
    }

    function getSeconds() as Number {
        return _seconds;
    }

    function getProblem() as String {
        return _problem;
    }

    function canResend() as Boolean {
        return _canResend;
    }

    function record() as Void {
        var recorder = new Recorder(self);
        _recorder = recorder;
        _delivery = new Delivery(self);
        _seconds = 0;
        if (!recorder.start()) {
            onRecordingFailed("Can't use the microphone");
            return;
        }
        buzz();
        _clock.start(method(:onSecond), 1000, true);
        show(PHASE_LISTENING);
    }

    //! START or a tap: whatever makes sense right now.
    function press() as Void {
        if (_phase == PHASE_LISTENING) {
            // The press that opened the app may still be under way, and must not end the recording.
            if (_seconds > 0) {
                stopRecording();
            }
        } else if (_phase == PHASE_FAILED && _canResend) {
            send();
        } else if (_phase == PHASE_FAILED) {
            record();
        }
    }

    //! Drops the message, whatever stage it's in.
    function cancel() as Void {
        _clock.stop();
        var delivery = _delivery;
        _delivery = null;
        if (delivery != null) {
            delivery.cancel();
        }
        var recorder = _recorder;
        if (recorder != null) {
            recorder.stop();
        }
    }

    function onSecond() as Void {
        _seconds++;
        if (_seconds >= MAX_SECONDS) {
            stopRecording();
        }
        WatchUi.requestUpdate();
    }

    function onAudio(data as ByteArray) as Void {
        var delivery = _delivery;
        if (delivery != null) {
            delivery.addAudio(data);
        }
    }

    function onRecorded() as Void {
        var delivery = _delivery;
        if (delivery != null) {
            delivery.endAudio();
            send();
        }
    }

    function onRecordingFailed(reason as String) as Void {
        onUndelivered(reason, false);
    }

    function onDelivered() as Void {
        buzz();
        show(PHASE_SENT);
        _clock.start(method(:leave), CLOSE_MS, false);
    }

    function onUndelivered(reason as String, canResend as Boolean) as Void {
        if (_delivery == null) {
            return; // already cancelled
        }
        _clock.stop();
        _problem = reason;
        _canResend = canResend;
        buzz();
        show(PHASE_FAILED);
    }

    function leave() as Void {
        WatchUi.popView(WatchUi.SLIDE_IMMEDIATE);
    }

    private function stopRecording() as Void {
        _clock.stop();
        show(PHASE_SENDING);
        var recorder = _recorder;
        if (recorder != null) {
            recorder.stop();
        }
    }

    private function send() as Void {
        var delivery = _delivery;
        if (delivery != null) {
            show(PHASE_SENDING);
            delivery.send();
        }
    }

    private function show(phase as Phase) as Void {
        _phase = phase;
        WatchUi.requestUpdate();
    }

    private function buzz() as Void {
        Attention.vibrate([new Attention.VibeProfile(50, 200)]);
    }
}
