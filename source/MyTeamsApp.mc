using Toybox.Application;
using Toybox.Background;
using Toybox.Lang;
using Toybox.System;
using Toybox.Time;
using Toybox.WatchUi;

// Shown on the About page (swipe up in the full view).
// 0.1.x = personal sideload with built-in teams and key; 1.0.0 = first Store
// version, teams and the user's own key come from the phone settings.
const APP_VERSION = "1.0.0";

//
// My Teams - a glance plus a full view with the scores of up to three
// football clubs, chosen in the phone settings (TeamSettings.mc).
//
//   Glance (swipe up from the watch face): one line, the most important
//     match right now - live first, then kicked off, then just finished,
//     then about to start - kept fresh by the 5-minute background fetch.
//   Full view (tap the glance): per team, the live score or last result
//     and the next fixture, fetched fresh every time it opens.
//
// (:background) because Garmin also constructs the App class inside the
// background process and when showing the glance. Keep initialize() light.
//
(:background)
class MyTeamsApp extends Application.AppBase {

    function initialize() {
        AppBase.initialize();
    }

    function onStart(state as Lang.Dictionary?) as Void {
    }

    function onStop(state as Lang.Dictionary?) as Void {
    }

    function getInitialView() as [ WatchUi.Views ] or [ WatchUi.Views, WatchUi.InputDelegates ] {
        schedule();
        var view = new MyTeamsView();
        return [ view, new MyTeamsDelegate(view) ];
    }

    function getGlanceView() as [ WatchUi.GlanceView ] or [ WatchUi.GlanceView, WatchUi.GlanceViewDelegate ] or Null {
        schedule();
        return [ new MyTeamsGlanceView() ];
    }

    // Every 5 minutes, the shortest Garmin allows - but only once a team
    // and a key are set.
    function schedule() as Void {
        if (!(Toybox has :Background)) {
            return;
        }
        if (!TeamSettings.ready()) {
            Background.deleteTemporalEvent();
        } else if (Background.getTemporalEventRegisteredTime() == null) {
            Background.registerForTemporalEvent(new Time.Duration(5 * 60));
        }
    }

    // New teams or key from the phone. The full view notices the change
    // when it redraws and fetches again.
    function onSettingsChanged() as Void {
        schedule();
        WatchUi.requestUpdate();
    }

    function getServiceDelegate() as [ System.ServiceDelegate ] {
        return [ new MyTeamsScoreService() ];
    }

    // The background run has already saved its result (ScoreService.finish),
    // so this only redraws if the glance or full view is on screen.
    function onBackgroundData(data as Application.PersistableType) as Void {
        WatchUi.requestUpdate();
    }
}
