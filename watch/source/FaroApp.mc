import Toybox.Application;
import Toybox.Lang;
import Toybox.System;
import Toybox.WatchUi;

(:background, :glance)
class FaroApp extends Application.AppBase {
    private var _close as Method() as Void?;

    function initialize() {
        AppBase.initialize();
    }

    //! Opening the app is what starts a message, so there is no start screen.
    //! The glance and the background service never call this, so the compiler needn't look for the message code there.
    (:typecheck([disableGlanceCheck, disableBackgroundCheck]))
    function getInitialView() as [Views] or [Views, InputDelegates] {
        // The app sends saved notes itself while it's open.
        Outbox.pause();
        var message = new Message();
        _close = message.method(:close);
        return [new MessageView(message), new MessageDelegate(message)];
    }

    //! Garmin also calls this for the glance and the background service, which have nothing to close.
    function onStop(state as Dictionary?) as Void {
        var close = _close;
        if (close != null) {
            close.invoke();
            Outbox.sweep();
            Outbox.schedule(Outbox.SOON);
        }
    }

    (:typecheck(disableBackgroundCheck))
    function getGlanceView() as [GlanceView] or [GlanceView, GlanceViewDelegate] or Null {
        return [new FaroGlance()];
    }

    (:typecheck(disableGlanceCheck))
    function getServiceDelegate() as [System.ServiceDelegate] {
        return [new SavedSender()];
    }
}
