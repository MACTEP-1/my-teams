using Toybox.Application.Storage;
using Toybox.Background;
using Toybox.Communications;
using Toybox.Lang;
using Toybox.System;
using Toybox.Time;
using Toybox.Time.Gregorian;

//
// ScoreService.mc - My Teams' background fetch (feeds the glance line).
// Same as milan-personal's background fetch: every 5 minutes Garmin runs
// this in a small background process; it fetches ONE team's matches from
// yesterday to tomorrow (UTC) from football-data.org, shrinks them and
// saves them itself (see finish()).
// One request per run: several chained requests didn't fit Garmin's
// 30-second background limit on a real watch (milan-personal 1.4.0).
//
(:background)
class MyTeamsScoreService extends System.ServiceDelegate {

    // At most this many matches per team. The window is 3 days and a club
    // rarely plays more than once in that, so this is just a safety net.
    const MAX_MATCHES = 3;

    private var _teamId as Lang.Number = 0;

    function initialize() {
        ServiceDelegate.initialize();
    }

    // ONE request per run (see ScoreLogic.mc for why); finish() stores
    // which team is next in "myTeamsNextTid" after every run.
    function onTemporalEvent() as Void {
        var token = MyTeamsSecrets.FOOTBALL_DATA_TOKEN;
        if (token.length() == 0) {
            System.println("MyTeams: no API token - fill in source/Secrets.mc (My Teams)");
            Background.exit({ "err" => "nokey" });
            return;
        }
        var ids = FollowTeams.IDS;
        if (ids.size() == 0) {
            Background.exit({ "err" => "noteams" });
            return;
        }
        var next = Storage.getValue("myTeamsNextTid");
        _teamId = (next instanceof Lang.Number && ids.indexOf(next) >= 0) ? next as Lang.Number : ids[0] as Lang.Number;
        System.println(stamp() + "MyTeams: background run, fetching team " + _teamId.format("%d"));

        var now = Time.now();
        var day = new Time.Duration(Gregorian.SECONDS_PER_DAY);
        var from = now.subtract(day) as Time.Moment;
        var to = now.add(day);

        // Query string built by hand rather than relying on
        // makeWebRequest to append GET parameters.
        var url = "https://api.football-data.org/v4/teams/" + _teamId.format("%d")
            + "/matches?dateFrom=" + utcDate(from) + "&dateTo=" + utcDate(to);
        Communications.makeWebRequest(url, null, {
            :method => Communications.HTTP_REQUEST_METHOD_GET,
            :headers => { "X-Auth-Token" => token },
            :responseType => Communications.HTTP_RESPONSE_CONTENT_TYPE_JSON
        }, method(:onResponse));
    }

    // Error codes worth knowing when reading the Debug Console:
    //   -104 = no phone connection, -300 = timed out,
    //   -402 = response too large, -403 = out of memory,
    //   400 = bad request, 403 = bad/missing token, 404 = unknown team ID,
    //   429 = rate limited.
    function onResponse(code as Lang.Number, data as Lang.Dictionary or Lang.String or Null) as Void {
        System.println(stamp() + "MyTeams: team " + _teamId.format("%d") + " HTTP " + code.format("%d"));
        if (code != 200 || !(data instanceof Lang.Dictionary)) {
            // Keep the last good result and move on to the next team.
            finish(null);
            return;
        }

        var out = [] as Lang.Array<Lang.Dictionary>;
        var raw = (data as Lang.Dictionary)["matches"];
        if (raw instanceof Lang.Array) {
            for (var i = 0; i < raw.size() && out.size() < MAX_MATCHES; i += 1) {
                var m = raw[i];
                if (m instanceof Lang.Dictionary) {
                    var small = shrink(m);
                    if (small != null) {
                        small["tid"] = _teamId;
                        out.add(small);
                        // Debug Console only (kickoff is in UTC).
                        System.println(stamp() + "MyTeams:   " + small["h"] + " v " + small["a"]
                            + " status=" + small["s"] + " kickoff=" + m["utcDate"]
                            + " goals=" + small["hg"] + "-" + small["ag"]);
                    }
                }
            }
        }
        finish(out);
    }

    // Save from here, NOT from MyTeamsApp.onBackgroundData() like the watch
    // faces do. A face is nearly always running, so it gets every result;
    // this app is nearly always closed, and Garmin then keeps only the last
    // run's data until it's opened - teams would be lost and "next team"
    // would never move on. Writing Storage from the background needs
    // Connect IQ 3.2.0+ (the manifest requires 4.2.0).
    function finish(matches as Lang.Array or Null) as Void {
        var now = Time.now().value();
        if (matches != null) {
            ScoreLogic.merge(_teamId, matches as Lang.Array, now);
        }
        Storage.setValue("myTeamsNextTid", ScoreLogic.nextTeam(_teamId, now));
        System.println(stamp() + "MyTeams: " + ((matches != null) ? "saved" : "kept the last result"));
        Background.exit({ "tid" => _teamId });
    }

    // "Sat 08:40 " - local time prefix for the log lines. On the watch these
    // go to GARMIN/APPS/LOGS/<PRG NAME>.TXT if that file exists (create it
    // by hand to switch logging on), which is the only way to see what the
    // background fetch did on real hardware.
    function stamp() as Lang.String {
        var t = Gregorian.info(Time.now(), Time.FORMAT_MEDIUM);
        return (t.day_of_week as Lang.String) + " " + t.hour.format("%02d") + ":" + t.min.format("%02d") + " ";
    }

    // One match -> {k: kickoff (Unix seconds), s: status, h/a: 3-letter
    // team codes, hg/ag: goals (-1 = not known yet)}.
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
            // In football-data.org v4, fullTime holds the running score
            // during a live match; fall back to halfTime just in case.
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

    // "2026-11-29T19:45:00Z" -> Unix seconds. Gregorian.moment() treats
    // its inputs as UTC, which is what football-data.org sends.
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
        var moment = Gregorian.moment({
            :year => y, :month => mo, :day => d,
            :hour => h, :minute => mi, :second => 0
        });
        return moment.value();
    }

    function part(s as Lang.String, from as Lang.Number, to as Lang.Number) as Lang.Number or Null {
        var piece = s.substring(from, to);
        return (piece == null) ? null : piece.toNumber();
    }

    // Moment -> "YYYY-MM-DD" in UTC.
    function utcDate(m as Time.Moment) as Lang.String {
        var i = Gregorian.utcInfo(m, Time.FORMAT_SHORT);
        return i.year.format("%04d") + "-" + (i.month as Lang.Number).format("%02d") + "-" + i.day.format("%02d");
    }
}
