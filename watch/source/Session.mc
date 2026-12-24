import Toybox.Attention;
import Toybox.Audio.Output;
import Toybox.Lang;
import Toybox.Timer;
import Toybox.WatchUi;

enum Phase {
    PHASE_LISTENING,
    PHASE_SENDING,
    PHASE_WAITING,
    PHASE_REPLYING,
    PHASE_SENT,
    PHASE_FAILED
}

//! What happens after pressing one of the two buttons: a single message, or a
//! call that alternates between listening and Faro's reply until you hang up.
class Session {
    private const MESSAGE_SECONDS = 120;
    private const CALL_SECONDS = 60;
    private const CLOSE_MS = 1500;

    private var _callId as String?;
    private var _turn as Turn?;
    private var _recorder as Recorder?;
    private var _speech as Speech?;
    private var _clock as Timer.Timer = new Timer.Timer();

    private var _phase as Phase = PHASE_LISTENING;
    private var _seconds as Number = 0;
    private var _text as String = "";

    function initialize(isCall as Boolean) {
        _callId = isCall ? Relay.newId() : null;
    }

    function isCall() as Boolean {
        return _callId != null;
    }

    function getPhase() as Phase {
        return _phase;
    }

    function getSeconds() as Number {
        return _seconds;
    }

    //! Faro's reply, or what went wrong.
    function getText() as String {
        return _text;
    }

    function listen() as Void {
        close();
        _seconds = 0;
        var turn = new Turn(_callId, self);
        var recorder = new Recorder(turn);
        _turn = turn;
        _recorder = recorder;
        if (!recorder.start()) {
            turn.fail("Can't use the microphone");
            return;
        }
        buzz();
        _clock.start(method(:onSecond), 1000, true);
        show(PHASE_LISTENING, "");
    }

    //! START or a tap: whatever makes sense right now.
    function press() as Void {
        if (_phase == PHASE_LISTENING) {
            send();
        } else if (_phase == PHASE_REPLYING || _phase == PHASE_FAILED) {
            listen();
        }
    }

    //! Stops recording, sending and playing: drops the message or hangs up.
    function close() as Void {
        _clock.stop();
        var turn = _turn;
        if (turn != null) {
            turn.cancel();
        }
        var recorder = _recorder;
        if (recorder != null) {
            recorder.stop();
        }
        if (_speech != null) {
            _speech = null;
            Output.registerStateChangeHandler(null);
            Output.stop();
        }
        _turn = null;
        _recorder = null;
    }

    function onSecond() as Void {
        _seconds++;
        if (_seconds >= (isCall() ? CALL_SECONDS : MESSAGE_SECONDS)) {
            send();
        }
        WatchUi.requestUpdate();
    }

    function onWaiting() as Void {
        show(PHASE_WAITING, "");
    }

    function onSent() as Void {
        buzz();
        show(PHASE_SENT, "");
        _clock.start(method(:leave), CLOSE_MS, false);
    }

    function onReply(text as String, hasSpeech as Boolean) as Void {
        buzz();
        show(PHASE_REPLYING, text);
        if (hasSpeech) {
            _speech = new Speech();
            Output.registerStateChangeHandler(method(:onPlayback));
        }
    }

    function onSpeech(data as ByteArray, isLast as Boolean) as Void {
        var speech = _speech;
        if (speech == null) {
            return;
        }
        speech.add(data, isLast);
        if (Output.getState() != Output.PLAYBACK_PLAYING) {
            Output.play(speech, 0);
        }
    }

    function onFailed(reason as String) as Void {
        close();
        buzz();
        show(PHASE_FAILED, reason);
    }

    //! When Faro finishes talking, it's your turn again.
    function onPlayback(state as Output.PlaybackState) as Void {
        var speech = _speech;
        if (state == Output.PLAYBACK_STOPPED && speech != null && speech.isEnded()) {
            listen();
        }
    }

    function leave() as Void {
        WatchUi.popView(WatchUi.SLIDE_IMMEDIATE);
    }

    private function send() as Void {
        _clock.stop();
        show(PHASE_SENDING, "");
        var recorder = _recorder;
        if (recorder != null) {
            recorder.stop();
        }
    }

    private function show(phase as Phase, text as String) as Void {
        _phase = phase;
        _text = text;
        WatchUi.requestUpdate();
    }

    private function buzz() as Void {
        Attention.vibrate([new Attention.VibeProfile(50, 200)]);
    }
}
