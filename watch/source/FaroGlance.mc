import Toybox.Graphics;
import Toybox.Lang;
import Toybox.WatchUi;

//! Faro's row in the glance list. Selecting it opens the app.
(:glance)
class FaroGlance extends WatchUi.GlanceView {
    function initialize() {
        GlanceView.initialize();
    }

    function onUpdate(dc as Dc) as Void {
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        var waiting = Outbox.waiting().size();
        dc.drawText(0, dc.getHeight() / 2, Graphics.FONT_GLANCE, waiting > 0 ? "Faro: " + waiting + " to send" : "Message Faro",
            Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
    }
}
