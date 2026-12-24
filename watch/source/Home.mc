import Toybox.Graphics;
import Toybox.Lang;
import Toybox.WatchUi;

module Colors {
    const MESSAGE = 0x00AAFF;
    const PROBLEM = 0xFF5500;
}

//! One button that fills the screen.
class HomeView extends WatchUi.View {
    function initialize() {
        View.initialize();
    }

    function onUpdate(dc as Dc) as Void {
        var center = Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER;
        var x = dc.getWidth() / 2;
        var y = dc.getHeight() / 2;
        var offset = dc.getFontHeight(Graphics.FONT_LARGE) / 2;
        dc.setColor(Graphics.COLOR_WHITE, Colors.MESSAGE);
        dc.clear();
        dc.drawText(x, y - offset / 2, Graphics.FONT_LARGE, "Message Faro", center);
        dc.drawText(x, y + offset, Graphics.FONT_XTINY, "START", center);
    }
}

class HomeDelegate extends WatchUi.BehaviorDelegate {
    function initialize() {
        BehaviorDelegate.initialize();
    }

    //! START, or a tap anywhere.
    function onSelect() as Boolean {
        var message = new Message();
        WatchUi.pushView(new MessageView(message), new MessageDelegate(message), WatchUi.SLIDE_IMMEDIATE);
        message.record();
        return true;
    }
}
