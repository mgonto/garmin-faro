import Toybox.Application;
import Toybox.Background;
import Toybox.Lang;
import Toybox.Notifications;
import Toybox.Time;

//! Notes that couldn't be sent yet, kept in the watch's storage.
//!
//! The app and the background service can run at the same time. Only the app changes the list of ids.
//! The service marks a note as finished by replacing it with its number of pieces, and the app sweeps
//! those up later, because deleting takes more memory than the service has to spare.
(:background, :glance)
module Outbox {
    //! The service has 64 KB for everything. In the simulator it runs out between 24 and 28 KB pieces.
    const PIECE_BYTES = 16000;
    const SOON = 5 * 60; // the shortest Garmin allows
    const LATER = 60 * 60;
    const SERVICE_SECONDS = 30;
    const STUCK_ATTEMPTS = 5;

    //! The ids still to send, oldest first.
    function waiting() as Array<String> {
        var ids = list();
        var found = [] as Array<String>;
        for (var i = 0; i < ids.size(); i++) {
            if (Application.Storage.getValue(ids[i]) instanceof Dictionary) {
                found.add(ids[i]);
            }
        }
        return found;
    }

    function open(id as String) as SavedNote? {
        var saved = Application.Storage.getValue(id);
        return saved instanceof Dictionary ? new SavedNote(id, saved as Dictionary) : null;
    }

    function add(note as Note, pieces as Number) as Void {
        store(note, 0, 0, pieces);
        var ids = list();
        ids.add(note.id);
        setList(ids);
    }

    function store(note as Note, attempts as Number, piece as Number, pieces as Number) as Void {
        Application.Storage.setValue(note.id, {
            "recordedAt" => note.recordedAt,
            "text" => note.text,
            "attempts" => attempts,
            "piece" => piece,
            "pieces" => pieces
        });
    }

    function finish(id as String, pieces as Number) as Void {
        Application.Storage.setValue(id, pieces);
        Application.Storage.setValue("refusal", null);
    }

    //! Remembers that the service is at work, so the app won't send the same notes at the same moment.
    function setServiceRunning(running as Boolean) as Void {
        Application.Storage.setValue("service", running ? Time.now().value() : 0);
    }

    function isServiceRunning() as Boolean {
        var since = Application.Storage.getValue("service");
        return since instanceof Number && Time.now().value() - since < SERVICE_SECONDS;
    }

    //! Frees the space of finished notes.
    function sweep() as Void {
        var ids = list();
        var left = [] as Array<String>;
        for (var i = 0; i < ids.size(); i++) {
            var saved = Application.Storage.getValue(ids[i]);
            if (saved instanceof Dictionary) {
                left.add(ids[i]);
            } else if (saved instanceof Number) {
                deletePieces(ids[i], saved);
            }
        }
        if (left.size() < ids.size()) {
            setList(left);
        }
    }

    function deletePieces(id as String, pieces as Number) as Void {
        for (var i = 0; i < pieces; i++) {
            Application.Storage.deleteValue(id + i);
        }
        Application.Storage.deleteValue(id);
    }

    //! Has the watch run SavedSender every so many seconds for as long as something is waiting.
    function schedule(seconds as Number) as Void {
        if (waiting().size() == 0) {
            Background.deleteTemporalEvent();
        } else {
            Background.registerForTemporalEvent(new Time.Duration(seconds));
        }
    }

    //! Keeps the service away while the app is open. It still runs once in case the app never closes properly.
    function pause() as Void {
        if (waiting().size() == 0) {
            Background.deleteTemporalEvent();
        } else {
            Background.registerForTemporalEvent(Time.now().add(new Time.Duration(2 * SOON)));
        }
    }

    function notify(title as String, reason as String) as Void {
        // Garmin's default action would open the app, and that starts a recording.
        Notifications.showNotification(title, reason, {
            :actions => [] as Array<Notifications.Action>,
            :dismissPrevious => false
        });
    }

    function list() as Array<String> {
        var ids = Application.Storage.getValue("notes");
        return ids instanceof Array ? ids as Array<String> : [] as Array<String>;
    }

    function setList(ids as Array<String>) as Void {
        Application.Storage.setValue("notes", ids as Array<Application.Storage.ValueType>);
    }
}
