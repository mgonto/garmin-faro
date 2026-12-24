import Toybox.Complications;
import Toybox.Lang;
import Toybox.WatchUi;

//! Pressing and holding the bottom of the face opens Faro, which starts recording by itself.
//! Garmin doesn't pass short taps to watch faces.
class FaceDelegate extends WatchUi.WatchFaceDelegate {
    private var _view as FaceView;

    function initialize(view as FaceView) {
        WatchFaceDelegate.initialize();
        _view = view;
    }

    function onPress(clickEvent as ClickEvent) as Boolean {
        if (clickEvent.getCoordinates()[1] < FaceView.FARO_TOP) {
            return false;
        }
        try {
            var faro = findFaro();
            if (faro != null) {
                Complications.exitTo(faro);
                return true;
            }
        } catch (e instanceof Lang.Exception) {
            // Garmin's own error says nothing useful here, so show the notice below.
        }
        _view.showNotice("Can't open Faro");
        return true;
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
