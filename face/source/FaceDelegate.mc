import Toybox.Complications;
import Toybox.Lang;
import Toybox.WatchUi;

//! Pressing and holding the top of the face opens Garmin's heart rate screen, and the bottom opens
//! Faro, which starts recording by itself.
//! Garmin doesn't pass short taps to watch faces.
class FaceDelegate extends WatchUi.WatchFaceDelegate {
    private var _view as FaceView;

    function initialize(view as FaceView) {
        WatchFaceDelegate.initialize();
        _view = view;
    }

    function onPress(clickEvent as ClickEvent) as Boolean {
        var y = clickEvent.getCoordinates()[1];
        if (y < FaceView.HEART_BOTTOM) {
            open(new Complications.Id(Complications.COMPLICATION_TYPE_HEART_RATE), "Can't open that");
            return true;
        }
        if (y >= FaceView.FARO_TOP) {
            open(findFaro(), "Can't open Faro");
            return true;
        }
        return false;
    }

    private function open(id as Complications.Id?, problem as String) as Void {
        try {
            if (id != null) {
                Complications.exitTo(id);
                return;
            }
        } catch (e instanceof Lang.Exception) {
            // Garmin's own error says nothing useful here, so show the notice below.
        }
        _view.showNotice(problem);
    }

    //! Looked up on every press, so reinstalling Faro can't leave the face with an old id.
    private function findFaro() as Complications.Id? {
        var all = Complications.getComplications();
        for (var next = all.next(); next != null; next = all.next()) {
            if (next.getType() == Complications.COMPLICATION_TYPE_INVALID && "Talk to Faro".equals(next.longLabel)) {
                return next.complicationId;
            }
        }
        return null;
    }
}
