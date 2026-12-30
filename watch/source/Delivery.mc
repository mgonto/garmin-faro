import Toybox.Communications;
import Toybox.Lang;
import Toybox.Timer;

typedef DeliveryListener as interface {
    function onDelivery(outcome as Outcome, reason as String) as Void;
};

//! Sends one note while the app is open, trying again after short outages.
class Delivery {
    //! For a busy service. Without a connection, waiting here rarely helps, and the note can be saved.
    private const MAX_TRIES = 5;
    private const MAX_OFFLINE_TRIES = 2;
    //! Doubles with every try: 1, 2, 4, then 8 seconds.
    private const RETRY_MS = 1000;
    //! Uploading over Bluetooth is slow, and AssemblyAI may take 30 seconds.
    private const PATIENCE_MS = 90000;

    private var _listener as DeliveryListener;
    private var _note as Note;
    private var _courier as Courier;
    private var _timer as Timer.Timer = new Timer.Timer();
    private var _failures as Number = 0;
    private var _retrying as Boolean = false;

    function initialize(listener as DeliveryListener, note as Note) {
        _listener = listener;
        _note = note;
        _courier = new Courier(self, note);
    }

    function send() as Void {
        _courier.next();
    }

    function cancel() as Void {
        _timer.stop();
        _courier.stop();
    }

    function onAsking(note as Note) as Void {
        if (!_retrying) {
            _failures = 0; // the step before this one worked
        }
        _retrying = false;
        _timer.start(method(:onSilence), PATIENCE_MS, false);
    }

    function onOutcome(outcome as Outcome, reason as String, code as Number) as Void {
        _timer.stop();
        _failures++;
        if (outcome == HELD_UP && code != Communications.BLE_CONNECTION_UNAVAILABLE && !_note.isStuck()
                && _failures < (Courier.isBusy(code) ? MAX_TRIES : MAX_OFFLINE_TRIES)) {
            Services.useFreshUrls = true;
            _timer.start(method(:retry), RETRY_MS << (_failures - 1), false);
        } else {
            _listener.onDelivery(outcome, reason);
        }
    }

    function retry() as Void {
        _retrying = true;
        _courier.next();
    }

    //! The watch can lose a request without ever reporting back.
    function onSilence() as Void {
        Services.useFreshUrls = true;
        _courier.stop();
        _listener.onDelivery(HELD_UP, "No answer");
    }
}
