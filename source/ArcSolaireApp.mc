import Toybox.Application;
import Toybox.Lang;
import Toybox.WatchUi;

class ArcSolaireApp extends Application.AppBase {

    function initialize() {
        AppBase.initialize();
    }

    function getInitialView() {
        return [new ArcSolaireView()];
    }

    function onSettingsChanged() as Void {
        WatchUi.requestUpdate();
    }
}
