//
// FollowTeams.mc - which clubs My Teams follows.
//
// football-data.org team IDs, up to 3, in priority order (the first one
// wins when two are live at once and the glance has room for only one).
// Some IDs: 98 AC Milan, 108 Inter, 109 Juventus, 113 Napoli, 57 Arsenal,
// 61 Chelsea, 86 Real Madrid, 81 Barcelona, 5 Bayern, 524 PSG. The full
// list of 96 clubs is in garmin\tools\team_ids.json.
//
// Sideloaded apps can't get settings from the Garmin Connect phone app,
// so the list lives here. Not secret, so this file IS committed.
// (:background) so the background fetch (and the glance) can read it.
(:background)
module FollowTeams {
    // 98 = AC Milan, 61 = Chelsea, 86 = Real Madrid
    const IDS = [98, 61, 86];
}
