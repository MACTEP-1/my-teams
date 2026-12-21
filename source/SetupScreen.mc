using Toybox.Communications;
using Toybox.Graphics;
using Toybox.Lang;
using Toybox.System;

//
// SetupScreen.mc - what the full view shows until a team and a
// football-data.org key are set. The app does nothing without a key, so
// this has to get people to the guide: scan the QR code, or tap to have
// Garmin Connect offer the page as a notification on the phone.
//
module SetupScreen {

    const GUIDE_URL = "https://mactep-1.github.io/my-teams/setup.html";

    // QR code for GUIDE_URL, made by tools/make_qr.py - regenerate it if
    // the address changes. One number per row, highest bit on the left.
    const QR_SIZE = 29;
    const QR_ROWS = [
        0x1fc4267f, 0x10483341, 0x1752245d, 0x1749435d,
        0x17497e5d, 0x1047f641, 0x1fd5557f, 0x0012ca00,
        0x1df18bc4, 0x111bd1c9, 0x0e7705d7, 0x1f8dbf02,
        0x0d57b8eb, 0x0236d149, 0x08d1086b, 0x112aeeaa,
        0x0ecd9f4b, 0x022ed1cd, 0x13e148b3, 0x0823bd2a,
        0x1577d9f0, 0x00111317, 0x1fdc935b, 0x105bbd1b,
        0x175789f2, 0x174117b7, 0x175146b9, 0x105bbf82,
        0x1fd4bde3
    ];

    function draw(dc as Graphics.Dc, message as Lang.String) as Void {
        var h = dc.getHeight();
        var cx = dc.getWidth() / 2;
        var center = Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER;

        dc.setColor(0xffcc00, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, h * 0.11, Graphics.FONT_TINY, "SETUP NEEDED", center);
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, h * 0.205, Graphics.FONT_XTINY, "Get your free key first", center);

        // Whole pixels per module (blurry edges don't scan), with the
        // 4-module white border the QR standard asks for.
        var px = (h * 0.49 / (QR_SIZE + 8)).toNumber();
        var box = px * (QR_SIZE + 8);
        var left = cx - box / 2;
        var top = (h * 0.52).toNumber() - box / 2;
        dc.fillRectangle(left, top, box, box);
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_TRANSPARENT);
        for (var y = 0; y < QR_SIZE; y += 1) {
            var bits = QR_ROWS[y] as Lang.Number;
            var run = 0;
            // One extra step past the end to close the last run.
            for (var x = 0; x <= QR_SIZE; x += 1) {
                if (x < QR_SIZE && ((bits >> (QR_SIZE - 1 - x)) & 1) == 1) {
                    run += 1;
                } else if (run > 0) {
                    dc.fillRectangle(left + (4 + x - run) * px, top + (4 + y) * px, run * px, px);
                    run = 0;
                }
            }
        }

        dc.setColor(0xffcc00, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, h * 0.84, Graphics.FONT_XTINY, message.length() > 0 ? message : "Scan or tap for steps", center);
    }

    // Returns the line to show at the bottom of the screen.
    function openGuide() as Lang.String {
        if (!System.getDeviceSettings().phoneConnected) {
            return "Phone not connected";
        }
        Communications.openWebPage(GUIDE_URL, null, null);
        return "Now check your phone";
    }
}
