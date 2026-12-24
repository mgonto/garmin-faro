import Toybox.Application;
import Toybox.Lang;
import Toybox.WatchUi;

(:glance)
class FaroApp extends Application.AppBase {
    function initialize() {
        AppBase.initialize();
    }

    //! Opening the app is what starts a message, so there is no start screen.
    //! The glance never calls this, so the compiler needn't look for the message code there.
    (:typecheck(disableGlanceCheck))
    function getInitialView() as [Views] or [Views, InputDelegates] {
        var message = new Message();
        return [new MessageView(message), new MessageDelegate(message)];
    }

    function getGlanceView() as [GlanceView] or [GlanceView, GlanceViewDelegate] or Null {
        return [new FaroGlance()];
    }
}
