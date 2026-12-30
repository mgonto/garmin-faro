import Toybox.Graphics;
import Toybox.Lang;
import Toybox.WatchUi;

module Colors {
    const MESSAGE = 0x00AAFF;
    const PROBLEM = 0xFF5500;
}

class MessageView extends WatchUi.View {
    private var _message as Message;
    private var _started as Boolean = false;

    function initialize(message as Message) {
        View.initialize();
        _message = message;
    }

    //! Also called when the app comes back into view, which must not start a second recording.
    function onShow() as Void {
        if (!_started) {
            _started = true;
            _message.record();
        }
    }

    function onUpdate(dc as Dc) as Void {
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_BLACK);
        dc.clear();

        var phase = _message.getPhase();
        if (phase == PHASE_LISTENING) {
            var seconds = _message.getSeconds();
            draw(dc, Colors.MESSAGE, "Listening", (seconds / 60) + ":" + (seconds % 60).format("%02d"),
                "START: send\nBACK: cancel");
        } else if (phase == PHASE_SENDING) {
            var older = _message.getOlderCount();
            draw(dc, Colors.MESSAGE, "Message", older > 0 ? "Sending " + older + " saved first..." : "Sending...",
                _message.canSave() ? "START: send later\nBACK: cancel" : "BACK: cancel");
        } else if (phase == PHASE_SENT) {
            draw(dc, Colors.MESSAGE, "Message", "Sent to Faro", "");
        } else if (phase == PHASE_SAVED) {
            draw(dc, Colors.MESSAGE, "Message", "Saved for later", "Sends when online\nBACK: close");
        } else {
            draw(dc, Colors.PROBLEM, "Problem", _message.getProblem(),
                _message.canResend() ? "START: send again\nBACK: discard" : "START: record again\nBACK: close");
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

class MessageDelegate extends WatchUi.BehaviorDelegate {
    private var _message as Message;

    function initialize(message as Message) {
        BehaviorDelegate.initialize();
        _message = message;
    }

    //! START, or a tap anywhere.
    function onSelect() as Boolean {
        _message.press();
        return true;
    }

    function onBack() as Boolean {
        _message.cancel();
        WatchUi.popView(WatchUi.SLIDE_IMMEDIATE);
        return true;
    }
}
