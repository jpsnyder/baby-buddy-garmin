import Toybox.Application;
import Toybox.WatchUi;
import Toybox.Graphics;
import Toybox.Lang;

//! Glance card: title plus up to three running-timer rows from the
//! BbGlance snapshot, refreshed live. Unconfigured installs show a hint.
class BbGlanceView extends WatchUi.GlanceView {
    (:glance)
    function initialize() {
        GlanceView.initialize();
    }
    (:glance)
    function onUpdate(dc as Graphics.Dc) as Void {
        dc.setClip(0, 0, dc.getWidth(), dc.getHeight());
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_BLACK);
        dc.clear();
        var w = dc.getWidth();
        var h = dc.getHeight();
        // Title at the top; the launcher icon occupies the upper-left corner,
        // so keep the title centered/short to avoid overlap.
        dc.drawText(w / 2, h * 0.12, Graphics.FONT_SMALL, "Baby Buddy",
            Graphics.TEXT_JUSTIFY_CENTER);
        var rows = Application.Storage.getValue("bb_glance_rows");
        var y = h * 0.52;
        if (rows != null && rows instanceof Array && rows.size() > 0) {
            for (var i = 0; i < rows.size(); i += 1) {
                dc.drawText(w / 2, y, Graphics.FONT_MEDIUM, rows[i],
                    Graphics.TEXT_JUSTIFY_CENTER);
                y += 42;
            }
        } else {
            var cfg = Application.Storage.getValue("bb_glance_cfg");
            var hint = cfg == false ? "Set up in Connect" : "No running timers";
            dc.drawText(w / 2, h * 0.58, Graphics.FONT_SMALL, hint,
                Graphics.TEXT_JUSTIFY_CENTER);
        }
        // The glance process performs NO fetch and NO property access:
        // data arrives via the app process (appOpen + action callbacks).
    }
}

//! Optional glance delegate: required in the pair returned by
//! getGlanceView(); events are rare (initialize/onGlanceEvent only).
class BbGlanceViewDelegate extends WatchUi.GlanceViewDelegate {
    (:glance)
    function initialize() {
        GlanceViewDelegate.initialize();
    }
}

//! Baby Buddy widget: launch shows the running-timers list (the root wait
//! screen self-fetches it), with "+ Start timer" / "More..." at the end.
//!
//! Architecture:
//!   Watch app --BLE--> Garmin Connect Mobile on phone --HTTPS--> Baby Buddy
//!
//! Server timers are the source of truth (structured names
//! "<Activity>-BBapp:<index>" keep them visible in the Android app).
class BabyBuddyApp extends Application.AppBase {

    function initialize() {
        AppBase.initialize();
    }

    function onStart(state as Dictionary?) as Void {
        System.println("[BB] version " + $.Bb.VERSION);
    }

    function onStop(state as Dictionary?) as Void {
    }

    function getGlanceView() {
        return [new BbGlanceView(), new BbGlanceViewDelegate()];
    }

    function getInitialView() {
        // App process only (runs when the widget is opened): record the
        // config flag and refresh the glance snapshot. The glance process
        // never touches Application.Properties — that access is a hard
        // fault on CIQ 5.2.0-class runtimes, not a catchable exception.
        BbGlance.appOpen();
        // Root menu order: Log first (per user testing, actions are the
        // primary use). Keep in sync with BbMenus.pushMain().
        var menu = new WatchUi.Menu();
        menu.setTitle("Baby Buddy");
        menu.addItem("Log", :log);
        menu.addItem("Timers", :timers);
        menu.addItem("History", :history);
        menu.addItem("Check Connection", :ping);
        return [menu, new BbMenuDelegate(new MainMenuHandler())];
    }
}
