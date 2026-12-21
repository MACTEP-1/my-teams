using Toybox.Application.Storage;
using Toybox.Communications;
using Toybox.Graphics;
using Toybox.Lang;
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
    const MAX_TEAMS = 3;

    private var _fetching as Lang.Boolean = false;
    private var _index as Lang.Number = 0;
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

    // ---- Fetching ---------------------------------------------------------

    function refresh() as Void {
        if (_fetching) {
            return;
        }
        if (MyTeamsSecrets.FOOTBALL_DATA_TOKEN.length() == 0) {
            _status = "No API key - see Secrets.mc";
            WatchUi.requestUpdate();
            return;
        }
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
        var ids = FollowTeams.IDS;
        if (_index >= ids.size() || _index >= MAX_TEAMS) {
            finish();
            return;
        }
        var id = ids[_index] as Lang.Number;
        var url = "https://api.football-data.org/v4/teams/" + id.format("%d")
            + "/matches?dateFrom=" + _from + "&dateTo=" + _to;
        Communications.makeWebRequest(url, null, {
            :method => Communications.HTTP_REQUEST_METHOD_GET,
            :headers => { "X-Auth-Token" => MyTeamsSecrets.FOOTBALL_DATA_TOKEN },
            :responseType => Communications.HTTP_RESPONSE_CONTENT_TYPE_JSON
        }, method(:onResponse));
    }

    function onResponse(code as Lang.Number, data as Lang.Dictionary or Lang.String or Null) as Void {
        var id = FollowTeams.IDS[_index] as Lang.Number;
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
        // -104 = no phone connection, 403 = bad key, 429 = rate limited.
        _status = (_failed == 0) ? "" : "Couldn't update (" + _lastCode.format("%d") + ")";
        WatchUi.requestUpdate();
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

        dc.setColor(RED, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, h * 0.09, Graphics.FONT_TINY, "MY TEAMS", Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);

        var fx = Storage.getValue("myTeamsFixtures");
        var ids = FollowTeams.IDS;
        for (var i = 0; i < ids.size() && i < MAX_TEAMS; i += 1) {
            var team = (fx instanceof Lang.Dictionary) ? (fx as Lang.Dictionary)[ids[i]] : null;
            drawTeam(dc, cx, h, h * (0.18 + i * 0.245), team);
        }

        var footer = _status;
        if (footer.length() == 0) {
            footer = "Tap to refresh";
        }
        dc.setColor(DIM, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, h * 0.91, Graphics.FONT_XTINY, footer, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
    }

    function drawTeam(dc as Graphics.Dc, cx as Lang.Float, h as Lang.Number, y as Lang.Float, team) as Void {
        var center = Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER;
        if (!(team instanceof Lang.Dictionary)) {
            dc.setColor(DIM, Graphics.COLOR_TRANSPARENT);
            dc.drawText(cx, y + h * 0.075, Graphics.FONT_XTINY, "Loading...", center);
            return;
        }
        var t = team as Lang.Dictionary;
        var name = (t["name"] instanceof Lang.String) ? (t["name"] as Lang.String).toUpper() : "?";
        dc.setColor(DIM, Graphics.COLOR_TRANSPARENT);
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
            dc.drawText(cx, y + h * 0.075, Graphics.FONT_TINY, text, center);
        } else if (last instanceof Lang.Dictionary) {
            dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
            dc.drawText(cx, y + h * 0.075, Graphics.FONT_TINY, "Last: " + matchText(last as Lang.Dictionary), center);
        } else {
            dc.setColor(DIM, Graphics.COLOR_TRANSPARENT);
            dc.drawText(cx, y + h * 0.075, Graphics.FONT_XTINY, "No recent match", center);
        }

        var next = t["next"];
        dc.setColor(LIGHT, Graphics.COLOR_TRANSPARENT);
        if (next instanceof Lang.Dictionary) {
            var n = next as Lang.Dictionary;
            var k = n["k"] as Lang.Number;
            var line = ScoreLogic.dayText(k) + " " + ScoreLogic.clock(k) + "  " + n["h"] + " v " + n["a"];
            dc.drawText(cx, y + h * 0.155, Graphics.FONT_XTINY, line, center);
        } else {
            dc.drawText(cx, y + h * 0.155, Graphics.FONT_XTINY, "No fixture in 3 weeks", center);
        }
    }

    function matchText(m as Lang.Dictionary) as Lang.String {
        return "" + m["h"] + " " + ScoreLogic.goals(m["hg"]) + "-" + ScoreLogic.goals(m["ag"]) + " " + m["a"];
    }
}

// Tap (or the select button) re-fetches; Back closes the app as usual.
class MyTeamsDelegate extends WatchUi.BehaviorDelegate {

    private var _view as MyTeamsView;

    function initialize(view as MyTeamsView) {
        BehaviorDelegate.initialize();
        _view = view;
    }

    function onSelect() as Lang.Boolean {
        _view.refresh();
        return true;
    }
}
