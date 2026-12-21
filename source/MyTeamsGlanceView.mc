using Toybox.Application.Storage;
using Toybox.Graphics;
using Toybox.Lang;
using Toybox.Time;
using Toybox.WatchUi;

//
// MyTeamsGlanceView.mc - the one-row glance in the glance list.
//
//   MY TEAMS
//   MIL 0-0 PAR            (green while live)
//
// When nothing is on, it shows the soonest upcoming fixture from the full
// view's last fetch ("Sat 20: INT v MIL"), or a hint to open the app.
// Glances get very little memory (about 28-32 KB) and on many watches are
// drawn now and then rather than live, so this stays deliberately small.
//
(:glance)
class MyTeamsGlanceView extends WatchUi.GlanceView {

    const GREEN = 0x3ddc84;
    const RED = 0xe23b3b;

    function initialize() {
        GlanceView.initialize();
    }

    function onUpdate(dc as Graphics.Dc) as Void {
        var h = dc.getHeight();
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
        dc.clear();

        dc.setColor(RED, Graphics.COLOR_TRANSPARENT);
        dc.drawText(0, h * 0.25, Graphics.FONT_XTINY, "MY TEAMS", Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);

        var now = Time.now().value();
        var line = null as Lang.Array or Null;
        if (TeamSettings.ready()) {
            line = ScoreLogic.scoreLine(now, false);
        }
        var text;
        var color = Graphics.COLOR_WHITE;
        if (line != null) {
            text = line[0] as Lang.String;
            if ((line[1] as Lang.Number) == 4) {
                color = GREEN;
            }
        } else {
            text = TeamSettings.ready() ? nextFixtureText(now) : "Setup needed: tap";
        }
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        dc.drawText(0, h * 0.68, Graphics.FONT_SMALL, text, Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
    }

    // Soonest upcoming fixture saved by the full view ("myTeamsFixtures").
    function nextFixtureText(now as Lang.Number) as Lang.String {
        var fx = Storage.getValue("myTeamsFixtures");
        if (!(fx instanceof Lang.Dictionary)) {
            return "Open to load";
        }
        var best = null as Lang.Dictionary or Null;
        var ids = TeamSettings.teamIds();
        for (var i = 0; i < ids.size(); i += 1) {
            var team = (fx as Lang.Dictionary)[ids[i]];
            if (team instanceof Lang.Dictionary) {
                var n = team["next"];
                if (n instanceof Lang.Dictionary && n["k"] instanceof Lang.Number && (n["k"] as Lang.Number) > now
                        && (best == null || (n["k"] as Lang.Number) < (best["k"] as Lang.Number))) {
                    best = n;
                }
            }
        }
        if (best == null) {
            return "No fixtures soon";
        }
        return ScoreLogic.dayText(best["k"] as Lang.Number) + ": " + best["h"] + " v " + best["a"];
    }
}
