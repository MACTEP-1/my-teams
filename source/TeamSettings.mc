using Toybox.Application.Properties;
using Toybox.Lang;

//
// TeamSettings.mc - reads the phone settings (resources/settings/): up to
// three clubs and the user's OWN football-data.org API key. Nothing is built
// into the app: without a team and a key it only shows how to set it up.
//
// (:background) so the background fetch and the glance can use it too.
//
(:background)
module TeamSettings {

    const MAX_TEAMS = 3;

    // At least one team chosen and a key entered.
    function ready() as Lang.Boolean {
        return teamIds().size() > 0 && apiKey().length() > 0;
    }

    // The chosen teams in priority order, without blanks or repeats:
    // Team 1 (its list pick, or the typed-in ID when the list is on
    // "Other"), then Team 2 and Team 3 (0 = "None").
    function teamIds() as Lang.Array<Lang.Number> {
        var ids = [] as Lang.Array<Lang.Number>;
        var first = numberSetting("Team1Id");
        if (first <= 0) {
            first = numberSetting("Team1CustomId");
        }
        addTeam(ids, first);
        addTeam(ids, numberSetting("Team2Id"));
        addTeam(ids, numberSetting("Team3Id"));
        return ids;
    }

    function addTeam(ids as Lang.Array<Lang.Number>, id as Lang.Number) as Void {
        if (id > 0 && ids.indexOf(id) < 0 && ids.size() < MAX_TEAMS) {
            ids.add(id);
        }
    }

    function numberSetting(key as Lang.String) as Lang.Number {
        var v = Properties.getValue(key);
        return (v instanceof Lang.Number) ? v as Lang.Number : 0;
    }

    // The key without the spaces that easily come along when pasting it.
    function apiKey() as Lang.String {
        var v = Properties.getValue("FootballDataKey");
        if (!(v instanceof Lang.String)) {
            return "";
        }
        var key = v as Lang.String;
        var from = 0;
        var to = key.length();
        while (from < to && " ".equals(key.substring(from, from + 1))) {
            from += 1;
        }
        while (to > from && " ".equals(key.substring(to - 1, to))) {
            to -= 1;
        }
        var trimmed = key.substring(from, to);
        return (trimmed == null) ? "" : trimmed;
    }

    // Changes whenever a team or the key does, so the full view can tell
    // it needs to fetch again.
    function signature() as Lang.String {
        return teamIds().toString() + apiKey();
    }
}
