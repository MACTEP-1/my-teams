using Toybox.Application.Storage;
using Toybox.Lang;
using Toybox.System;
using Toybox.Time;
using Toybox.Time.Gregorian;

//
// ScoreLogic.mc - bookkeeping for My Teams' glance line (same logic as
// milan-personal's ScoreLogic.mc and the public faces' TeamScoreLogic.mc).
//
// Each background run (ScoreService.mc) fetches ONE team. This module
// merges that team's matches into the stored list and decides which team
// the next run fetches: teams with a match about to start or in progress
// every run (taking turns if several), otherwise all teams in turn.
// It also turns the stored list into the glance's one-line text.
//
// (:background) so the glance can use it: when an app runs as a glance,
// code marked :background is included.
//
(:background)
module ScoreLogic {

    // 4 = live, 3 = kicked off but the delayed data hasn't switched to
    // live yet, 2 = recently finished, 1 = about to start, 0 = don't show.
    // A match that has just kicked off outranks another team's final
    // score (changed after Milan-Parma, Dec 2026: the face kept showing
    // Real Madrid's FT result for the first minutes of Milan's match).
    function matchRank(m as Lang.Dictionary, now as Lang.Number) as Lang.Number {
        var k = m["k"];
        var s = m["s"];
        if (!(k instanceof Lang.Number) || !(s instanceof Lang.String)) {
            return 0;
        }
        if (s.equals("IN_PLAY") || s.equals("PAUSED") || s.equals("EXTRA_TIME") || s.equals("PENALTY_SHOOTOUT")) {
            // Time-boxed so a stale "live" score can't stick around forever
            // if the phone drops off mid-match.
            return (now < k + 4 * 3600) ? 4 : 0;
        }
        if (s.equals("FINISHED") || s.equals("AWARDED")) {
            return (now >= k && now < k + 5 * 3600) ? 2 : 0;
        }
        if (s.equals("SCHEDULED") || s.equals("TIMED")) {
            if (now >= k && now < k + 3 * 3600) {
                return 3;
            }
            return (now >= k - 90 * 60 && now < k) ? 1 : 0;
        }
        return 0; // POSTPONED, SUSPENDED, CANCELLED
    }

    function storedList() as Lang.Array {
        var data = Storage.getValue("myTeamsScore");
        if (data instanceof Lang.Dictionary) {
            var list = (data as Lang.Dictionary)["m"];
            if (list instanceof Lang.Array) {
                return list as Lang.Array;
            }
        }
        return [];
    }

    // Replace team `tid`'s entries with `fresh`. Also drops anything that
    // kicked off more than 6 hours ago, and any other team's copy of a
    // match that's in `fresh` (two followed teams playing each other).
    function merge(tid as Lang.Number, fresh as Lang.Array, now as Lang.Number) as Void {
        var keep = [] as Lang.Array<Lang.Dictionary>;
        var old = storedList();
        for (var i = 0; i < old.size(); i += 1) {
            var o = old[i];
            if (o instanceof Lang.Dictionary && o["tid"] instanceof Lang.Number && o["tid"] != tid
                    && o["k"] instanceof Lang.Number && (o["k"] as Lang.Number) > now - 6 * 3600
                    && !contains(fresh, o)) {
                keep.add(o);
            }
        }
        for (var i = 0; i < fresh.size(); i += 1) {
            var f = fresh[i];
            if (f instanceof Lang.Dictionary) {
                keep.add(f);
            }
        }
        Storage.setValue("myTeamsScore", { "t" => now, "m" => keep });
    }

    function contains(list as Lang.Array, m as Lang.Dictionary) as Lang.Boolean {
        for (var i = 0; i < list.size(); i += 1) {
            var x = list[i];
            if (x instanceof Lang.Dictionary && x["k"] == m["k"]
                    && x["h"] instanceof Lang.String && m["h"] instanceof Lang.String
                    && (x["h"] as Lang.String).equals(m["h"] as Lang.String)
                    && x["a"] instanceof Lang.String && m["a"] instanceof Lang.String
                    && (x["a"] as Lang.String).equals(m["a"] as Lang.String)) {
                return true;
            }
        }
        return false;
    }

    function teamActive(id as Lang.Number, list as Lang.Array, now as Lang.Number) as Lang.Boolean {
        for (var i = 0; i < list.size(); i += 1) {
            var m = list[i];
            if (m instanceof Lang.Dictionary && m["tid"] == id) {
                var r = matchRank(m, now);
                if (r == 1 || r == 3 || r == 4) {
                    return true;
                }
            }
        }
        return false;
    }

    // The team the next background run should fetch.
    function nextTeam(last as Lang.Number or Null, now as Lang.Number) as Lang.Number {
        var ids = TeamSettings.teamIds();
        if (ids.size() == 0) {
            return 0;
        }
        var list = storedList();
        var active = [] as Lang.Array<Lang.Number>;
        for (var i = 0; i < ids.size(); i += 1) {
            var id = ids[i] as Lang.Number;
            if (teamActive(id, list, now)) {
                active.add(id);
            }
        }
        var pool = (active.size() > 0) ? active : ids;
        var idx = (last == null) ? -1 : pool.indexOf(last);
        return pool[(idx + 1) % pool.size()] as Lang.Number;
    }

    // The glance/score line, or null when nothing is in its window.
    // Returns [text, rank]; rank 4 = live, 3 = kicked off (data not live
    // yet), 2 = just finished, 1 = about to start. Two live matches take
    // turns every 5 seconds when `rotate` is true.
    function scoreLine(now as Lang.Number, rotate as Lang.Boolean) as Lang.Array or Null {
        var list = storedList();
        var ids = TeamSettings.teamIds();
        var bestRank = 0;
        for (var i = 0; i < list.size(); i += 1) {
            var m = list[i];
            if (m instanceof Lang.Dictionary && ids.indexOf(m["tid"]) >= 0) {
                var r = matchRank(m, now);
                if (r > bestRank) {
                    bestRank = r;
                }
            }
        }
        if (bestRank == 0) {
            return null;
        }
        var picks = [] as Lang.Array<Lang.Dictionary>;
        for (var t = 0; t < ids.size(); t += 1) {
            for (var i = 0; i < list.size(); i += 1) {
                var m = list[i];
                if (m instanceof Lang.Dictionary && m["tid"] == ids[t] && matchRank(m, now) == bestRank) {
                    picks.add(m);
                }
            }
        }
        if (picks.size() == 0) {
            return null;
        }
        var best = picks[0];
        if (bestRank == 4) {
            if (rotate && picks.size() > 1) {
                best = picks[(now / 5) % picks.size()];
            }
        } else {
            for (var i = 1; i < picks.size(); i += 1) {
                var k = picks[i]["k"] as Lang.Number;
                var bestK = best["k"] as Lang.Number;
                if ((bestRank == 2 && k > bestK) || (bestRank == 1 && k < bestK)) {
                    best = picks[i];
                }
            }
        }
        var home = best["h"] as Lang.String;
        var away = best["a"] as Lang.String;
        var text;
        if (bestRank == 1 || bestRank == 3) {
            var kick = best["k"] as Lang.Number;
            text = (now < kick) ? home + " v " + away + " " + clock(kick) : home + " v " + away;
        } else {
            text = home + " " + goals(best["hg"]) + "-" + goals(best["ag"]) + " " + away;
            if (bestRank == 2) {
                text = text + " FT";
            } else if ((best["s"] as Lang.String).equals("PAUSED")) {
                text = text + " HT";
            }
        }
        return [text, bestRank];
    }

    function goals(g) as Lang.String {
        return (g instanceof Lang.Number && g >= 0) ? g.format("%d") : "0";
    }

    // Unix seconds -> local "20:45" (or 12-hour "08:45" if the watch is
    // set to 12-hour time).
    function clock(t as Lang.Number) as Lang.String {
        var info = Gregorian.info(new Time.Moment(t), Time.FORMAT_SHORT);
        var hour = info.hour;
        if (!System.getDeviceSettings().is24Hour) {
            hour = hour % 12;
            if (hour == 0) { hour = 12; }
        }
        return hour.format("%02d") + ":" + info.min.format("%02d");
    }

    // Unix seconds -> local "Sat 20".
    function dayText(t as Lang.Number) as Lang.String {
        var info = Gregorian.info(new Time.Moment(t), Time.FORMAT_MEDIUM);
        return (info.day_of_week as Lang.String) + " " + (info.day as Lang.Number).format("%d");
    }
}
