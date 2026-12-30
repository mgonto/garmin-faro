import Toybox.Application;
import Toybox.Background;
import Toybox.Communications;
import Toybox.Lang;
import Toybox.System;

//! Sends saved notes while the app is closed. Garmin stops it after 30 seconds, and the next run continues.
(:background)
class SavedSender extends System.ServiceDelegate {
    //! About four hours with a phone but no luck.
    private const WARN_ATTEMPTS = 50;

    private var _ids as Array<String> = [];
    private var _note as SavedNote?;
    private var _refusal as String?;
    private var _heldUp as Boolean = false;

    function initialize() {
        ServiceDelegate.initialize();
    }

    function onTemporalEvent() as Void {
        Outbox.setServiceRunning(true);
        Services.useFreshUrls = true;
        _ids = Outbox.waiting();
        next();
    }

    function onAsking(note as Note) as Void {
        if (note instanceof SavedNote && note.attempts == WARN_ATTEMPTS) {
            Outbox.notify("Message to Faro is waiting", "Still can't send it");
        }
    }

    function onOutcome(outcome as Outcome, reason as String, code as Number) as Void {
        var note = _note;
        if (outcome == HELD_UP) {
            _heldUp = true;
            // The rest would fail too, unless the trouble is with this one note.
            if (note == null || !note.isStuck() || code == Communications.BLE_CONNECTION_UNAVAILABLE) {
                leave();
                return;
            }
        } else if (outcome == REFUSED) {
            _refusal = reason;
        } else if (note != null) {
            note.finish();
            if (outcome == UNUSABLE) {
                Outbox.notify("Saved message not sent", reason);
            }
        }
        next();
    }

    private function next() as Void {
        if (_ids.size() == 0) {
            leave();
            return;
        }
        var id = _ids[0];
        _ids = _ids.slice(1, null);
        var note = Outbox.open(id);
        _note = note;
        if (note == null) {
            next();
        } else {
            new Courier(self, note).next();
        }
    }

    private function leave() as Void {
        var refusal = _refusal;
        // Once per problem, not every hour.
        if (refusal != null && !refusal.equals(Application.Storage.getValue("refusal"))) {
            Outbox.notify("Message to Faro is waiting", refusal);
            Application.Storage.setValue("refusal", refusal);
        }
        Outbox.schedule(refusal == null || _heldUp ? Outbox.SOON : Outbox.LATER);
        Outbox.setServiceRunning(false);
        Background.exit(null);
    }
}
