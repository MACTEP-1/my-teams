using Toybox.Application.Storage;
using Toybox.Communications;
using Toybox.Graphics;
using Toybox.Lang;
using Toybox.Math;
using Toybox.System;
using Toybox.Time;
using Toybox.Time.Gregorian;
using Toybox.WatchUi;

//
// MyTeamsView.mc - the full view (tap the glance).
//
//                MY TEAMS
//                 MILAN
//          LIVE  MIL 0-0 PAR          (green)
//          Sat 20 20:45  INT v MIL
//                CHELSEA
//          Last: CHE 3-0 LIV
//          Sun 21 08:30  ARS v CHE
//                  ...
//
// Every time it opens (and on a tap) it fetches each team's matches from
// 10 days ago to 3 weeks ahead, one team after another. This runs in the
// foreground, so - unlike the background fetch - it has plenty of memory
// and no 30-second limit. Until the fetch finishes it shows the last saved
// result ("myTeamsFixtures", which the glance also uses for "next fixture").
//
class MyTeamsView extends WatchUi.View {

    const GREEN = 0x3ddc84;
    const RED = 0xe23b3b;
    const DIM = 0x999999;
    const LIGHT = 0xbbbbbb;

    private var _fetching as Lang.Boolean = false;
    private var _index as Lang.Number = 0;
    private var _ids as Lang.Array<Lang.Number> = [] as Lang.Array<Lang.Number>;
    private var _signature as Lang.String = ""; // settings used by the last fetch
    private var _fresh as Lang.Dictionary = {};
    private var _failed as Lang.Number = 0;
    private var _lastCode as Lang.Number = 0;
    private var _status as Lang.String = "";
    private var _from as Lang.String = "";
    private var _to as Lang.String = "";

    function initialize() {
        View.initialize();
    }

    function onShow() as Void {
        refresh();
    }

    // Tap: fetch again, or open the setup guide when there's no key yet.
    function select() as Void {
        if (TeamSettings.ready()) {
            refresh();
        } else {
            _status = SetupScreen.openGuide();
            WatchUi.requestUpdate();
        }
    }

    // ---- Fetching ---------------------------------------------------------

    function refresh() as Void {
        if (_fetching) {
            return;
        }
        _signature = TeamSettings.signature();
        if (!TeamSettings.ready()) {
            WatchUi.requestUpdate(); // onUpdate shows SetupScreen
            return;
        }
        _ids = TeamSettings.teamIds();
        var now = Time.now();
        _from = utcDate(now.subtract(new Time.Duration(10 * Gregorian.SECONDS_PER_DAY)) as Time.Moment);
        _to = utcDate(now.add(new Time.Duration(21 * Gregorian.SECONDS_PER_DAY)));
        _fetching = true;
        _index = 0;
        _failed = 0;
        _fresh = {};
        _status = "Updating...";
        WatchUi.requestUpdate();
        requestNext();
    }

    function requestNext() as Void {
        if (_index >= _ids.size()) {
            finish();
            return;
        }
        var id = _ids[_index];
        var url = "https://api.football-data.org/v4/teams/" + id.format("%d")
            + "/matches?dateFrom=" + _from + "&dateTo=" + _to;
        Communications.makeWebRequest(url, null, {
            :method => Communications.HTTP_REQUEST_METHOD_GET,
            :headers => { "X-Auth-Token" => TeamSettings.apiKey() },
            :responseType => Communications.HTTP_RESPONSE_CONTENT_TYPE_JSON
        }, method(:onResponse));
    }

    function onResponse(code as Lang.Number, data as Lang.Dictionary or Lang.String or Null) as Void {
        var id = _ids[_index];
        System.println("MyTeams view: team " + id.format("%d") + " HTTP " + code.format("%d"));
        if (code == 200 && data instanceof Lang.Dictionary) {
            var team = summarize(id, (data as Lang.Dictionary)["matches"]);
            _fresh[id] = team;
            shareWithGlance(id, team);
        } else {
            // Keep what we had for this team.
            _failed += 1;
            _lastCode = code;
            var old = Storage.getValue("myTeamsFixtures");
            if (old instanceof Lang.Dictionary && (old as Lang.Dictionary)[id] != null) {
                _fresh[id] = (old as Lang.Dictionary)[id];
            }
        }
        _index += 1;
        requestNext();
    }

    // Give the glance line the same scores this screen just fetched.
    function shareWithGlance(id as Lang.Number, team as Lang.Dictionary) as Void {
        var list = [] as Lang.Array<Lang.Dictionary>;
        var parts = ["live", "last", "next"];
        for (var i = 0; i < parts.size(); i += 1) {
            var m = team[parts[i]];
            if (m instanceof Lang.Dictionary) {
                m["tid"] = id;
                list.add(m);
            }
        }
        ScoreLogic.merge(id, list, Time.now().value());
    }

    function finish() as Void {
        _fetching = false;
        Storage.setValue("myTeamsFixtures", _fresh);
        _status = (_failed == 0) ? "" : errorText(_lastCode);
        WatchUi.requestUpdate();
    }

    function errorText(code as Lang.Number) as Lang.String {
        if (code == -104 || code == -2) {
            return "Phone not connected";
        }
        if (code == 400 || code == 401) {
            return "Check your key";
        }
        if (code == 403 || code == 404) {
            return "Check key and teams"; // or a club the free plan lacks
        }
        if (code == 429) {
            return "Wait a minute, retry"; // free plan: 10 requests a minute
        }
        return "Couldn't update (" + code.format("%d") + ")";
    }

    // A team's match list -> {name, live, last, next}; missing keys = none.
    function summarize(id as Lang.Number, matches) as Lang.Dictionary {
        var out = {} as Lang.Dictionary;
        if (!(matches instanceof Lang.Array)) {
            return out;
        }
        var now = Time.now().value();
        for (var i = 0; i < matches.size(); i += 1) {
            var m = matches[i];
            if (!(m instanceof Lang.Dictionary)) {
                continue;
            }
            if (out["name"] == null) {
                var name = ownName(id, m);
                if (name != null) {
                    out["name"] = name;
                }
            }
            var small = shrink(m);
            if (small == null) {
                continue;
            }
            var s = small["s"] as Lang.String;
            var k = small["k"] as Lang.Number;
            if (s.equals("IN_PLAY") || s.equals("PAUSED") || s.equals("EXTRA_TIME") || s.equals("PENALTY_SHOOTOUT")) {
                out["live"] = small;
            } else if (s.equals("FINISHED") || s.equals("AWARDED")) {
                var last = out["last"];
                if (last == null || k > ((last as Lang.Dictionary)["k"] as Lang.Number)) {
                    out["last"] = small;
                }
            } else if (s.equals("SCHEDULED") || s.equals("TIMED")) {
                var next = out["next"];
                if (k > now - 3 * 3600 && (next == null || k < ((next as Lang.Dictionary)["k"] as Lang.Number))) {
                    out["next"] = small;
                }
            }
        }
        return out;
    }

    // The followed club's own short name ("Milan"), from whichever side it's on.
    function ownName(id as Lang.Number, m as Lang.Dictionary) as Lang.String or Null {
        var sides = [m["homeTeam"], m["awayTeam"]];
        for (var i = 0; i < 2; i += 1) {
            var t = sides[i];
            if (t instanceof Lang.Dictionary && t["id"] == id) {
                var n = t["shortName"];
                if (n instanceof Lang.String && n.length() > 0) {
                    return n;
                }
                n = t["name"];
                return (n instanceof Lang.String) ? n : null;
            }
        }
        return null;
    }

    // Same shrinking as the background fetch (ScoreService.mc).
    function shrink(m as Lang.Dictionary) as Lang.Dictionary or Null {
        var kick = parseUtc(m["utcDate"]);
        var home = m["homeTeam"];
        var away = m["awayTeam"];
        if (kick == null || !(home instanceof Lang.Dictionary) || !(away instanceof Lang.Dictionary)) {
            return null;
        }
        var hg = -1;
        var ag = -1;
        var score = m["score"];
        if (score instanceof Lang.Dictionary) {
            var goals = score["fullTime"];
            if (!(goals instanceof Lang.Dictionary) || !(goals["home"] instanceof Lang.Number)) {
                goals = score["halfTime"];
            }
            if (goals instanceof Lang.Dictionary) {
                if (goals["home"] instanceof Lang.Number) { hg = goals["home"] as Lang.Number; }
                if (goals["away"] instanceof Lang.Number) { ag = goals["away"] as Lang.Number; }
            }
        }
        var status = m["status"];
        return {
            "k" => kick,
            "s" => (status instanceof Lang.String) ? status : "",
            "h" => teamCode(home),
            "a" => teamCode(away),
            "hg" => hg,
            "ag" => ag
        };
    }

    function teamCode(t as Lang.Dictionary) as Lang.String {
        var tla = t["tla"];
        if (tla instanceof Lang.String && tla.length() > 0) {
            return tla;
        }
        var name = t["shortName"];
        if (name instanceof Lang.String && name.length() > 0) {
            var cut = (name.length() > 3) ? name.substring(0, 3) : name;
            if (cut != null) {
                return cut.toUpper();
            }
        }
        return "?";
    }

    function parseUtc(s) as Lang.Number or Null {
        if (!(s instanceof Lang.String) || s.length() < 16) {
            return null;
        }
        var y = part(s, 0, 4);
        var mo = part(s, 5, 7);
        var d = part(s, 8, 10);
        var h = part(s, 11, 13);
        var mi = part(s, 14, 16);
        if (y == null || mo == null || d == null || h == null || mi == null) {
            return null;
        }
        return Gregorian.moment({
            :year => y, :month => mo, :day => d,
            :hour => h, :minute => mi, :second => 0
        }).value();
    }

    function part(s as Lang.String, from as Lang.Number, to as Lang.Number) as Lang.Number or Null {
        var piece = s.substring(from, to);
        return (piece == null) ? null : piece.toNumber();
    }

    function utcDate(m as Time.Moment) as Lang.String {
        var i = Gregorian.utcInfo(m, Time.FORMAT_SHORT);
        return i.year.format("%04d") + "-" + (i.month as Lang.Number).format("%02d") + "-" + i.day.format("%02d");
    }

    // ---- Drawing ----------------------------------------------------------

    function onUpdate(dc as Graphics.Dc) as Void {
        var w = dc.getWidth();
        var h = dc.getHeight();
        var cx = w * 0.5;
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
        dc.clear();

        if (!TeamSettings.ready()) {
            SetupScreen.draw(dc, _status);
            return;
        }
        // Teams or key changed on the phone while this was open.
        if (!_fetching && !_signature.equals(TeamSettings.signature())) {
            refresh();
        }

        // Font heights differ a lot between watches, so the rows are spaced
        // from the real heights. Where three teams don't fit with the title
        // and the footer hint (small-screen watches), those are dropped.
        var ids = TeamSettings.teamIds();
        var n = ids.size();
        var small = dc.getFontHeight(Graphics.FONT_XTINY).toFloat();
        var row = 0.4 * (small + dc.getFontHeight(Graphics.FONT_TINY));
        // Not lower than this: the round edge cuts off a wide last row
        // (seen on the Forerunner 265 with 0.835).
        var top = h * 0.18;
        var bottom = h * 0.79;
        var roomy = n * 2 * row + (n - 1) * small * 0.7 <= bottom - top;
        if (!roomy) {
            top = h * 0.10;
            bottom = h * 0.82;
        }
        var gap = 0.0;
        if (n > 1) {
            gap = (bottom - top - n * 2 * row) / (n - 1);
            if (gap > small * 1.6) {
                gap = small * 1.6;
            }
        }
        var y = (top + bottom - (n * 2 * row + (n - 1) * gap)) / 2;

        var center = Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER;
        if (roomy) {
            dc.setColor(RED, Graphics.COLOR_TRANSPARENT);
            dc.drawText(cx, h * 0.09, Graphics.FONT_TINY, "MY TEAMS", center);
        }
        var fx = Storage.getValue("myTeamsFixtures");
        for (var i = 0; i < n; i += 1) {
            var team = (fx instanceof Lang.Dictionary) ? (fx as Lang.Dictionary)[ids[i]] : null;
            drawTeam(dc, cx, y, row, team);
            y += 2 * row + gap;
        }
        var footer = (_status.length() == 0) ? "Tap to refresh" : _status;
        if (roomy || _status.length() > 0) {
            dc.setColor(DIM, Graphics.COLOR_TRANSPARENT);
            dc.drawText(cx, h * (roomy ? 0.91 : 0.95), Graphics.FONT_XTINY, footer, center);
        }
    }

    // Three rows, `row` apart: name, live/last score, next fixture.
    function drawTeam(dc as Graphics.Dc, cx as Lang.Float, y as Lang.Float, row as Lang.Float, team) as Void {
        var center = Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER;
        dc.setColor(DIM, Graphics.COLOR_TRANSPARENT);
        if (!(team instanceof Lang.Dictionary)) {
            dc.drawText(cx, y + row, Graphics.FONT_XTINY, _fetching ? "Loading..." : "No data yet", center);
            return;
        }
        var t = team as Lang.Dictionary;
        // No name = no matches at all in the window (e.g. summer break).
        var name = (t["name"] instanceof Lang.String) ? (t["name"] as Lang.String).toUpper() : "NO MATCHES FOUND";
        dc.drawText(cx, y, Graphics.FONT_XTINY, name, center);

        var live = t["live"];
        var last = t["last"];
        if (live instanceof Lang.Dictionary) {
            var l = live as Lang.Dictionary;
            var text = "LIVE  " + matchText(l);
            if ((l["s"] as Lang.String).equals("PAUSED")) {
                text = text + " HT";
            }
            dc.setColor(GREEN, Graphics.COLOR_TRANSPARENT);
            dc.drawText(cx, y + row, Graphics.FONT_TINY, text, center);
        } else if (last instanceof Lang.Dictionary) {
            dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
            dc.drawText(cx, y + row, Graphics.FONT_TINY, "Last: " + matchText(last as Lang.Dictionary), center);
        } else {
            dc.drawText(cx, y + row, Graphics.FONT_XTINY, "No recent match", center);
        }

        var next = t["next"];
        var line = "No fixture in 3 weeks";
        if (next instanceof Lang.Dictionary) {
            var n = next as Lang.Dictionary;
            var k = n["k"] as Lang.Number;
            var match = n["h"] + " v " + n["a"];
            var when = ScoreLogic.dayText(k) + " " + ScoreLogic.clock(k);
            var room = roomAt(dc, y + 2 * row);
            line = when + "  " + match;
            if (dc.getTextWidthInPixels(line, Graphics.FONT_XTINY) > room) {
                line = when + " " + match;
            }
            if (dc.getTextWidthInPixels(line, Graphics.FONT_XTINY) > room) {
                line = ScoreLogic.dayText(k) + " " + match; // no kickoff time
            }
        }
        dc.setColor(LIGHT, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, y + 2 * row, Graphics.FONT_XTINY, line, center);
    }

    // Width of the round screen where a FONT_XTINY row centered on y ends
    // up, measured at whichever edge of the row is closer to the rim.
    function roomAt(dc as Graphics.Dc, y as Lang.Float) as Lang.Float {
        var r = dc.getHeight() / 2.0;
        var off = y - r;
        if (off < 0) {
            off = -off;
        }
        off += dc.getFontHeight(Graphics.FONT_XTINY) * 0.35;
        return (off >= r) ? 0.0 : 2 * Math.sqrt(r * r - off * off).toFloat();
    }

    function matchText(m as Lang.Dictionary) as Lang.String {
        return "" + m["h"] + " " + ScoreLogic.goals(m["hg"]) + "-" + ScoreLogic.goals(m["ag"]) + " " + m["a"];
    }
}

// Tap (or the select button) re-fetches (or opens the setup guide), swipe up (or down button) opens
// the About page; Back closes the app as usual.
class MyTeamsDelegate extends WatchUi.BehaviorDelegate {

    private var _view as MyTeamsView;

    function initialize(view as MyTeamsView) {
        BehaviorDelegate.initialize();
        _view = view;
    }

    function onSelect() as Lang.Boolean {
        _view.select();
        return true;
    }

    function onNextPage() as Lang.Boolean {
        WatchUi.pushView(new MyTeamsAboutView(), new WatchUi.BehaviorDelegate(), WatchUi.SLIDE_UP);
        return true;
    }
}

// Version and the credit line football-data.org's terms ask for (7.1) -
// keep that wording exactly.
class MyTeamsAboutView extends WatchUi.View {

    function initialize() {
        View.initialize();
    }

    function onUpdate(dc as Graphics.Dc) as Void {
        var center = Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER;
        var cx = dc.getWidth() * 0.5;
        var h = dc.getHeight();
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
        dc.clear();
        dc.setColor(0xe23b3b, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, h * 0.22, Graphics.FONT_TINY, "MY TEAMS", center);
        dc.setColor(0xbbbbbb, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, h * 0.33, Graphics.FONT_XTINY, "Version " + APP_VERSION, center);
        dc.drawText(cx, h * 0.50, Graphics.FONT_XTINY, "Football data provided", center);
        dc.drawText(cx, h * 0.60, Graphics.FONT_XTINY, "by the", center);
        dc.drawText(cx, h * 0.70, Graphics.FONT_XTINY, "Football-Data.org API", center);
    }
}
