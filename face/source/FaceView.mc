import Toybox.Activity;
import Toybox.ActivityMonitor;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.System;
import Toybox.Time;
import Toybox.WatchUi;

//! All positions are pixels on the Fenix 8 Solar 47 mm's 260 x 260 screen.
class FaceView extends WatchUi.WatchFace {
    //! Holding anywhere above this opens Garmin's heart rate screen. It ends a bit below the row.
    static const HEART_BOTTOM = 100;
    //! Holding anywhere from here down opens Faro. It starts well above the drawn button, because a
    //! fingertip covers more than the button and often lands a bit high.
    static const FARO_TOP = 160;

    private const BLUE = 0x55AAFF;
    private const LAVENDER = 0xAAAAFF;
    private const DIM = 0x5555AA;
    private const LEFT = Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER;
    private const CENTER = Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER;

    private var _digits as FontType;
    private var _text as FontType;
    private var _small as FontType;
    private var _minutesIcon as BitmapType;
    private var _stepsIcon as BitmapType;
    private var _heartIcon as BitmapType;
    private var _microphone as BitmapType;
    private var _shownRate as String = "";
    private var _notice as String?;

    function initialize() {
        WatchFace.initialize();
        _digits = font("BionicSemiBold", 150, Graphics.FONT_NUMBER_HOT);
        _text = font("RobotoCondensedRegular", 25, Graphics.FONT_XTINY);
        _small = font("RobotoCondensedRegular", 16, Graphics.FONT_XTINY);
        _minutesIcon = WatchUi.loadResource(Rez.Drawables.Minutes) as BitmapType;
        _stepsIcon = WatchUi.loadResource(Rez.Drawables.Steps) as BitmapType;
        _heartIcon = WatchUi.loadResource(Rez.Drawables.Heart) as BitmapType;
        _microphone = WatchUi.loadResource(Rez.Drawables.Microphone) as BitmapType;
    }

    //! Shown in the Faro spot until the watch goes back to sleep.
    function showNotice(notice as String) as Void {
        _notice = notice;
        WatchUi.requestUpdate();
    }

    function onEnterSleep() as Void {
        _notice = null;
        WatchUi.requestUpdate();
    }

    //! Every second after you raise your wrist, and once a minute otherwise.
    function onUpdate(dc as Dc) as Void {
        dc.clearClip();
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_BLACK);
        dc.clear();
        dc.setAntiAlias(true);

        drawLines(dc);
        drawTime(dc);
        drawActivity(dc);
        dc.drawBitmap(18, 63, _heartIcon);
        drawHeartRate(dc, heartRate());
        drawFaro(dc);
    }

    //! Every second while the watch sleeps. Garmin limits the power this may use,
    //! so it only redraws the heart rate, and only when it changed.
    function onPartialUpdate(dc as Dc) as Void {
        var rate = heartRate();
        if (!rate.equals(_shownRate)) {
            drawHeartRate(dc, rate);
        }
    }

    private function drawLines(dc as Dc) as Void {
        dc.setColor(LAVENDER, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(1);
        dc.drawLine(48, 24, 172, 24);
        dc.drawLine(172, 24, 178, 21);
        dc.drawLine(178, 21, 185, 11);
        dc.drawLine(22, 53, 88, 53);
        dc.drawLine(88, 53, 178, 203);
        dc.drawLine(7, 90, 110, 90);
        dc.drawLine(2, 146, 144, 146);
    }

    private function drawTime(dc as Dc) as Void {
        var now = Time.Gregorian.info(Time.now(), Time.FORMAT_MEDIUM);
        var hour = now.hour;
        if (!System.getDeviceSettings().is24Hour) {
            hour = (hour + 11) % 12 + 1;
        }
        dc.setColor(BLUE, Graphics.COLOR_TRANSPARENT);
        drawDigits(dc, 138, 90, hour);
        dc.setColor(LAVENDER, Graphics.COLOR_TRANSPARENT);
        drawDigits(dc, 159, 158, now.min);
        dc.drawText(47, 40, _text, now.day_of_week + " " + now.day, LEFT);
        dc.drawText(130, 13, _small, System.getSystemStats().battery.format("%d") + "%", CENTER);
    }

    //! Two big digits, closer together and bolder than the font makes them.
    private function drawDigits(dc as Dc, x as Number, y as Number, number as Number) as Void {
        var digits = [number / 10, number % 10] as Array<Number>;
        for (var i = 0; i < 2; i++) {
            for (var shift = -1; shift <= 1; shift++) {
                dc.drawText(x + i * 55 + shift, y, _digits, digits[i].toString(), CENTER);
            }
        }
    }

    private function drawActivity(dc as Dc) as Void {
        var info = ActivityMonitor.getInfo();
        var week = info.activeMinutesWeek;
        dc.drawBitmap(15, 100, _minutesIcon);
        drawCount(dc, 7, 109, 100, week != null ? week.total : null, info.activeMinutesWeekGoal);
        dc.drawBitmap(27, 156, _stepsIcon);
        drawCount(dc, 17, 165, 108, info.steps, info.stepGoal);
    }

    //! A number, with a bar under it showing how much of the goal is done.
    private function drawCount(dc as Dc, x as Number, y as Number, width as Number, count as Number?, goal as Number?) as Void {
        dc.setColor(LAVENDER, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x + 33, y, _text, count != null ? count.toString() : "--", LEFT);

        var done = 0;
        if (count != null && goal != null && goal > 0) {
            done = count < goal ? width * count / goal : width;
        }
        dc.setColor(DIM, Graphics.COLOR_TRANSPARENT);
        dc.fillRectangle(x, y + 18, width, 7);
        dc.setColor(LAVENDER, Graphics.COLOR_TRANSPARENT);
        dc.fillRectangle(x, y + 18, done, 7);
    }

    private function heartRate() as String {
        var info = Activity.getActivityInfo();
        var rate = info != null ? info.currentHeartRate : null;
        return rate != null ? rate.toString() : "--";
    }

    private function drawHeartRate(dc as Dc, rate as String) as Void {
        dc.setClip(42, 60, 44, 22);
        dc.setColor(LAVENDER, Graphics.COLOR_BLACK);
        dc.clear();
        dc.drawText(42, 71, _text, rate, LEFT);
        dc.clearClip();
        _shownRate = rate;
    }

    private function drawFaro(dc as Dc) as Void {
        var notice = _notice;
        dc.setColor(BLUE, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(2);
        dc.drawRoundedRectangle(52, 204, 156, 32, 16);
        dc.setColor(LAVENDER, Graphics.COLOR_TRANSPARENT);
        if (notice != null) {
            dc.drawText(130, 220, _text, notice, CENTER);
        } else {
            dc.drawBitmap(66, 210, _microphone);
            dc.drawText(88, 220, _text, "Talk to Faro", LEFT);
        }
    }

    private function font(face as String, size as Number, fallback as FontDefinition) as FontType {
        var font = Graphics.getVectorFont({:face => face, :size => size});
        return font != null ? font : fallback;
    }
}
