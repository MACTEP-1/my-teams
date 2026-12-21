using Toybox.Application;
using Toybox.Background;
using Toybox.Lang;
using Toybox.System;
using Toybox.Time;
using Toybox.WatchUi;

// Shown nowhere on the watch yet; bump with every sideload anyway.
const APP_VERSION = "0.1.1";

//
// My Teams - a glance plus a full view with the scores of up to three
// football clubs (FollowTeams.mc). Personal sideload for now.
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

    // Every 5 minutes, the shortest Garmin allows.
    function schedule() as Void {
        if (Toybox has :Background) {
            Background.registerForTemporalEvent(new Time.Duration(5 * 60));
        }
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
