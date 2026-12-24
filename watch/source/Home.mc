import Toybox.Graphics;
import Toybox.Lang;
import Toybox.System;
import Toybox.WatchUi;

module Colors {
    const MESSAGE = 0x00AAFF;
    const CALL = 0x00AA55;
    const PROBLEM = 0xFF5500;
}

//! Two buttons: the top half records a message, the bottom half calls Faro.
class HomeView extends WatchUi.View {
    function initialize() {
        View.initialize();
    }

    function onUpdate(dc as Dc) as Void {
        var width = dc.getWidth();
        var height = dc.getHeight();
        var middle = height / 2;
        dc.setColor(Graphics.COLOR_WHITE, Colors.MESSAGE);
        dc.clear();
        dc.setColor(Colors.CALL, Colors.CALL);
        dc.fillRectangle(0, middle, width, middle);
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
        dc.fillRectangle(0, middle - 2, width, 4);

        drawButton(dc, height * 27 / 100, "Message", "START");
        drawButton(dc, height * 73 / 100, "Call Faro", "DOWN");
    }

    private function drawButton(dc as Dc, y as Number, title as String, key as String) as Void {
        var center = Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER;
        var offset = dc.getFontHeight(Graphics.FONT_MEDIUM) / 2;
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(dc.getWidth() / 2, y - offset / 2, Graphics.FONT_MEDIUM, title, center);
        dc.drawText(dc.getWidth() / 2, y + offset, Graphics.FONT_XTINY, key, center);
    }
}

class HomeDelegate extends WatchUi.BehaviorDelegate {
    function initialize() {
        BehaviorDelegate.initialize();
    }

    function onKey(event as KeyEvent) as Boolean {
        var key = event.getKey();
        if (key == WatchUi.KEY_ENTER) {
            open(false);
            return true;
        }
        if (key == WatchUi.KEY_DOWN) {
            open(true);
            return true;
        }
        return false;
    }

    function onTap(event as ClickEvent) as Boolean {
        open(event.getCoordinates()[1] >= System.getDeviceSettings().screenHeight / 2);
        return true;
    }

    private function open(isCall as Boolean) as Void {
        var session = new Session(isCall);
        WatchUi.pushView(new SessionView(session), new SessionDelegate(session), WatchUi.SLIDE_IMMEDIATE);
        session.listen();
    }
}
