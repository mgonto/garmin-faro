import Toybox.Graphics;
import Toybox.Lang;
import Toybox.WatchUi;

class SessionView extends WatchUi.View {
    private var _session as Session;

    function initialize(session as Session) {
        View.initialize();
        _session = session;
    }

    function onUpdate(dc as Dc) as Void {
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_BLACK);
        dc.clear();

        var isCall = _session.isCall();
        var accent = isCall ? Colors.CALL : Colors.MESSAGE;
        var phase = _session.getPhase();
        if (phase == PHASE_LISTENING) {
            var seconds = _session.getSeconds();
            draw(dc, accent, "Listening", (seconds / 60) + ":" + (seconds % 60).format("%02d"),
                isCall ? "START: send\nBACK: hang up" : "START: send\nBACK: cancel");
        } else if (phase == PHASE_SENDING) {
            draw(dc, accent, isCall ? "Call" : "Message", "Sending...", "");
        } else if (phase == PHASE_WAITING) {
            draw(dc, accent, "Call", "Faro is thinking...", "BACK: hang up");
        } else if (phase == PHASE_REPLYING) {
            draw(dc, accent, "Faro", _session.getText(), "START: talk");
        } else if (phase == PHASE_SENT) {
            draw(dc, accent, "Message", "Sent to Faro", "");
        } else {
            draw(dc, Colors.PROBLEM, "Problem", _session.getText(), "START: record again");
        }
    }

    private function draw(dc as Dc, accent as Number, title as String, body as String, hint as String) as Void {
        var width = dc.getWidth();
        var height = dc.getHeight();
        var center = Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER;

        dc.setColor(accent, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(width / 40);
        dc.drawCircle(width / 2, height / 2, width / 2 - width / 80);
        dc.drawText(width / 2, height * 17 / 100, Graphics.FONT_TINY, title, center);

        new WatchUi.TextArea({
            :text => body,
            :color => Graphics.COLOR_WHITE,
            :backgroundColor => Graphics.COLOR_TRANSPARENT,
            :font => [Graphics.FONT_LARGE, Graphics.FONT_MEDIUM, Graphics.FONT_SMALL, Graphics.FONT_TINY, Graphics.FONT_XTINY],
            :justification => center,
            :locX => width * 12 / 100,
            :locY => height * 26 / 100,
            :width => width * 76 / 100,
            :height => height * 46 / 100
        }).draw(dc);

        dc.setColor(Graphics.COLOR_LT_GRAY, Graphics.COLOR_TRANSPARENT);
        dc.drawText(width / 2, height * 83 / 100, Graphics.FONT_XTINY, hint, center);
    }
}

class SessionDelegate extends WatchUi.BehaviorDelegate {
    private var _session as Session;

    function initialize(session as Session) {
        BehaviorDelegate.initialize();
        _session = session;
    }

    //! START, or a tap anywhere.
    function onSelect() as Boolean {
        _session.press();
        return true;
    }

    function onBack() as Boolean {
        _session.close();
        WatchUi.popView(WatchUi.SLIDE_IMMEDIATE);
        return true;
    }
}
