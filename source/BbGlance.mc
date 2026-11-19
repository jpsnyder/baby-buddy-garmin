import Toybox.Application;
import Toybox.System;
import Toybox.WatchUi;
import Toybox.Time;
import Toybox.Lang;

//! Glance-card data layer. All data crosses processes through
//! Application.Storage (verified readable in the glance process; note that
//! Application.Properties is NOT readable there — writing/reading it inside
//! the glance throws Illegal Access on CIQ 5.2.0 — so every API access from
//! the glance is catch-wrapped and simply skipped when refused).
//!
//!   "bb_glance_rows"  -> Array<String> like "Feeding 12:34" (max 3)
//!   "bb_glance_cfg"   -> Boolean: install is configured (app process writes)
//!   "bb_glance_stamp" -> epoch seconds of the last running-timers fetch
//!
//! Freshness: the snapshot is refreshed whenever the app process runs
//! (open / timers view / actions) and — where the device permits it — by
//! the glance itself; on background-glance devices the glance fetch is
//! refused and the update lands on the next browse of the card.
module BbGlance {

    //! Called from the APP process only, when the widget is opened.
    function appOpen() as Void {
        recordConfig();
        refresh(false);
    }

    //! Record the configured flag for the card hint (app process only).
    function recordConfig() as Void {
        try {
            Application.Storage.setValue("bb_glance_cfg", BbApi.configOk());
        } catch (e) {
            // Properties are not readable in the glance process
        }
    }

    //! Parse a /api/timers/ body into at most 3 short rows.
    function storeTimers(data) as Void {
        try {
            var labels = [];
            if (data != null && data instanceof Dictionary) {
                var results = data.get("results");
                if (results != null && results instanceof Array) {
                    for (var i = 0; i < results.size() && labels.size() < 3; i += 1) {
                        var tmr = results[i] as Dictionary;
                        var idx = BbMenus.timerKindFromName(tmr.get("name"));
                        if (idx == 0) {
                            continue;   // unmapped timers stay hidden (Android parity)
                        }
                        labels.add(BbMenus.shortKind(idx) + " "
                            + BbMenus.elapsedSafe(tmr.get("duration")));
                    }
                }
            }
            Application.Storage.setValue("bb_glance_rows", labels);
        } catch (e) {
            // A malformed body must never take the glare process down
        }
    }

    //! Fetch the running-timer list (throttled to 30 s). In the glance
    //! process this is catch-wrapped: where Properties/API access is
    //! refused the call is a silent no-op and the stored snapshot stays.
    function refresh(force as Boolean) as Void {
        try {
            if (!BbApi.configOk()) {
                return;
            }
            var epoch = Time.now().value();
            var last = Application.Storage.getValue("bb_glance_stamp");
            if (!force && last != null && (epoch - last) < 30) {
                return;
            }
            Application.Storage.setValue("bb_glance_stamp", epoch);
            BbApi.get("/api/timers/?limit=5",
                (new GlanceCallback()).method(:respond));
        } catch (e) {
            // Access refused in this process state; stored snapshot stands
        }
    }
}

//! Reads the response, stores the snapshot and triggers a card redraw
//! (supported on live-glance devices; refused ones draw next browse).
class GlanceCallback {
    function respond(rc as Number, data as Object) as Void {
        System.println("[BB] glance timers rc=" + rc);
        if (rc == 200) {
            BbGlance.storeTimers(data);
        }
        try {
            WatchUi.requestUpdate();
        } catch (e) {
            // redraw not permitted in this process state
        }
    }
}
