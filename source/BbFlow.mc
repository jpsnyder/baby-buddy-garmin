import Toybox.Application;
import Toybox.WatchUi;
import Toybox.Lang;

//! Event flows: build POST bodies, fire requests via BbApi, keep running
//! timer bookkeeping in Application.Storage, and show a result screen on the
//! async response callback.
//!
//! Timer bookkeeping keys: "bb_timer_<kind>" -> server timer id (Number).
//! Kinds: "feeding", "sleep", "tummy".
//!
//! NOTE on server enums: feeding type/method choices below mirror Baby
//! Buddy's Django model defaults. Confirm them against YOUR instance with
//! `tools/api-recon.sh` (OPTION /api/feedings/ shows allowed choices).
module BbFlow {

    // ------------------------------------------------------------------ //
    // Running timer bookkeeping
    // ------------------------------------------------------------------ //

    function hasTimer(kind as String) as Boolean {
        return Application.Storage.getValue("bb_timer_" + kind) != null;
    }

    function runningTimer(kind as String) {
        return Application.Storage.getValue("bb_timer_" + kind);
    }

    function setRunningTimer(kind as String, timerId as Number) as Void {
        Application.Storage.setValue("bb_timer_" + kind, timerId);
    }

    function clearRunningTimer(kind as String) as Void {
        Application.Storage.deleteValue("bb_timer_" + kind);
    }

    function kindLabel(kind as String) as String {
        if (kind.equals("sleep")) { return "Sleep"; }
        if (kind.equals("tummy")) { return "Tummy time"; }
        return "Feeding";
    }

    // ------------------------------------------------------------------ //
    // Result helpers
    // ------------------------------------------------------------------ //

    function showResult(label as String, lines as Array<String>) as Void {
        var view = new ResultView(label, lines);
        WatchUi.pushView(view, new ResultDelegate(view),
            WatchUi.SLIDE_IMMEDIATE);
    }

    //! Result shown at the END of an action chain (save/discard/start/
    //! timers-list outcomes): switchToView REPLACES the chain menu beneath
    //! it instead of stacking on top, so the view stack stays
    //! [main menu -> result] and back/auto-pop returns straight to the main
    //! menu. Only call from contexts at depth 2 (all chain callbacks are).
    function showOutcome(label as String, lines as Array<String>) as Void {
        var view = new ResultView(label, lines);
        WatchUi.switchToView(view, new ResultDelegate(view),
            WatchUi.SLIDE_IMMEDIATE);
    }

    //! Guard all flows with a config check.
    function configCheck(label as String) as Boolean {
        if (!BbApi.configOk()) {
            showResult(label, ["Not configured.", "Edit settings in the", "Garmin Connect app"]);
            return false;
        }
        return true;
    }

    //! Human text for a response code / DRF error body.
    function outcomeText(rc as Number, data as Object) as String {
        if (rc < 0) {
            // Negative codes are platform constants, not HTTP status codes:
            //  -2  BLE_HOST_TIMEOUT        phone/Connect app unreachable
            //  -3  BLE_SERVER_TIMEOUT       request stalled
            //  -1001 SECURE_CONNECTION_REQUIRED  (bad/expired HTTPS cert)
            if (rc == -2) { return "Phone not reachable (-2)"; }
            if (rc == -3) { return "Request timed out (-3)"; }
            if (rc == -1001) { return "HTTPS cert problem (-1001)"; }
            return "Network error " + rc;
        }
        if (rc == 201) { return "Saved!"; }
        if (rc == 204) { return "Timer discarded"; }
        if (rc == 200) { return "OK"; }
        if (rc == 401 || rc == 403) { return "Bad API token"; }
        if (rc == 404) { return "Bad URL (404)"; }
        if (rc == 400) { return "Rejected: " + detailText(data); }
        if (rc >= 500) { return "Server error " + rc; }
        return "HTTP " + rc;
    }

    //! First field-error out of a DRF 400 body, for quick diagnosis.
    function detailText(data as Object) as String {
        if (data instanceof Dictionary) {
            var keys = data.keys();
            if (keys.size() > 0) {
                var v = data.get(keys[0]);
                return keys[0] + ": " + (v == null ? "?" : v.toString());
            }
        }
        if (data instanceof String) {
            return data.toString();
        }
        return "check server log";
    }

    // ------------------------------------------------------------------ //
    // Connectivity
    // ------------------------------------------------------------------ //

    //! Small, harmless GET to verify URL + token + phone path.
    function ping() as Void {
        if (!configCheck("Check connection")) { return; }
        var cb = new PingCallback();
        BbApi.get("/api/timers/?limit=1", cb.method(:respond));
    }

    // ------------------------------------------------------------------ //
    // External timers (seen in GET /api/timers/): stop & save by id
    // ------------------------------------------------------------------ //

    function saveFeedingTimerId(timerId, type as String, method as String, amount) as Void {
        if (!configCheck("Feeding")) { return; }
        var cb = new SaveCallback("Feeding");
        BbApi.post("/api/feedings/", {
            "timer" => timerId,
            "type" => type,
            "method" => method,
            "amount" => amount
        }, cb.method(:respond));
    }

    function saveSleepTimerId(timerId, nap as Boolean) as Void {
        if (!configCheck("Sleep")) { return; }
        var cb = new SaveCallback("Sleep");
        BbApi.post("/api/sleep/", {
            "timer" => timerId,
            "nap" => nap
        }, cb.method(:respond));
    }

    function saveTummyTimerId(timerId) as Void {
        if (!configCheck("Tummy time")) { return; }
        var cb = new SaveCallback("Tummy time");
        BbApi.post("/api/tummy-times/", {
            "timer" => timerId
        }, cb.method(:respond));
    }

    //! Live servers compute "duration" for running timers in GET responses,
    //! so the list can show elapsed time without any parsing.
    function fetchTimers() as Void {
        if (!configCheck("Timers")) { return; }
        var cb = new TimersListCallback();
        BbApi.get("/api/timers/?limit=10", cb.method(:respond));
    }

    //! Discard a running timer WITHOUT logging an entry (DELETE).
    function discardTimer(timerId) as Void {
        if (!configCheck("Timers")) { return; }
        var cb = new DiscardCallback();
        BbApi.del("/api/timers/" + timerId + "/", cb.method(:respond));
    }

    // ------------------------------------------------------------------ //
    //! Quick-log saves with start = end = now (zero duration, no timer).
    function saveFeedingNow(type as String, method as String, amount) as Void {
        if (!configCheck("Feeding")) { return; }
        var cb = new SaveCallback("Feeding");
        BbApi.post("/api/feedings/", {
            "child" => BbApi.childId(),
            "start" => BbTime.now(),
            "end" => BbTime.now(),
            "type" => type,
            "method" => method,
            "amount" => amount
        }, cb.method(:respond));
    }

    function saveSleepNow(nap as Boolean) as Void {
        if (!configCheck("Sleep")) { return; }
        var cb = new SaveCallback("Sleep");
        BbApi.post("/api/sleep/", {
            "child" => BbApi.childId(),
            "start" => BbTime.now(),
            "end" => BbTime.now(),
            "nap" => nap
        }, cb.method(:respond));
    }

    function saveTummyNow() as Void {
        if (!configCheck("Tummy time")) { return; }
        var cb = new SaveCallback("Tummy time");
        BbApi.post("/api/tummy-times/", {
            "child" => BbApi.childId(),
            "start" => BbTime.now(),
            "end" => BbTime.now()
        }, cb.method(:respond));
    }

    function savePumpingNow(amount as Float) as Void {
        if (!configCheck("Pumping")) { return; }
        var cb = new SaveCallback("Pumping");
        BbApi.post("/api/pumping/", {
            "child" => BbApi.childId(),
            "start" => BbTime.now(),
            "end" => BbTime.now(),
            "amount" => amount
        }, cb.method(:respond));
    }

    // Diaper change (instant)
    // ------------------------------------------------------------------ //

    function postDiaper(wet as Boolean, solid as Boolean) as Void {
        if (!configCheck("Diaper")) { return; }
        var cb = new SaveCallback("Diaper");
        BbApi.post("/api/changes/", {
            "child" => BbApi.childId(),
            "time" => BbTime.now(),
            "wet" => wet,
            "solid" => solid
        }, cb.method(:respond));
    }

    // ------------------------------------------------------------------ //
    // Server timers (start / stop-and-save)
    // ------------------------------------------------------------------ //

    //! Structured timer naming (babybuddy-for-android compat): names ending
    //! "-BBapp:<activity index>" are mapped by the Android app to an activity
    //! so watch-started timers appear in its Timers screen.
    //! 1 = Feeding, 2 = Sleep, 3 = Tummy time, 4 = Pumping.
    function kindTimerName(kind as String) as String {
        if (kind.equals("tummy")) { return "Tummy-BBapp:3"; }
        if (kind.equals("sleep")) { return "Sleep-BBapp:2"; }
        if (kind.equals("pumping")) { return "Pumping-BBapp:4"; }
        return "Feeding-BBapp:1";
    }

    //! Pumping session saved from a server timer (amount in oz or null).
    function savePumpingTimerId(timerId, amount as Float) as Void {
        if (!configCheck("Pumping")) { return; }
        var cb = new SaveCallback("Pumping");
        BbApi.post("/api/pumping/", {
            "timer" => timerId,
            "amount" => amount
        }, cb.method(:respond));
    }

    //! Start a server-side timer for kind ("feeding" | "sleep" | "tummy").
    function startTimer(kind as String) as Void {
        if (!configCheck(kindLabel(kind))) { return; }
        var cb = new TimerStartCallback(kind);
        BbApi.post("/api/timers/", {
            "child" => BbApi.childId(),
            "name" => kindTimerName(kind)
        }, cb.method(:respond));
    }

    // ------------------------------------------------------------------ //
    // Feeding
    // ------------------------------------------------------------------ //

    function saveFeedingFromTimer(type as String, method as String, amount) as Void {
        if (!configCheck("Feeding")) { return; }
        var cb = new TimerSaveCallback("feeding");
        BbApi.post("/api/feedings/", {
            "timer" => runningTimer("feeding"),
            "type" => type,
            "method" => method,
            "amount" => amount
        }, cb.method(:respond));
    }

    function saveFeedingInstant(type as String, method as String, seconds as Number, amount) as Void {
        if (!configCheck("Feeding")) { return; }
        var cb = new SaveCallback("Feeding");
        BbApi.post("/api/feedings/", {
            "child" => BbApi.childId(),
            "start" => BbTime.secondsAgo(seconds),
            "end" => BbTime.now(),
            "type" => type,
            "method" => method,
            "amount" => amount
        }, cb.method(:respond));
    }

    // ------------------------------------------------------------------ //
    // Sleep
    // ------------------------------------------------------------------ //

    function saveSleepFromTimer(nap as Boolean) as Void {
        if (!configCheck("Sleep")) { return; }
        var cb = new TimerSaveCallback("sleep");
        BbApi.post("/api/sleep/", {
            "timer" => runningTimer("sleep"),
            "nap" => nap
        }, cb.method(:respond));
    }

    function saveSleepInstant(nap as Boolean, seconds as Number) as Void {
        if (!configCheck("Sleep")) { return; }
        var cb = new SaveCallback("Sleep");
        BbApi.post("/api/sleep/", {
            "child" => BbApi.childId(),
            "start" => BbTime.secondsAgo(seconds),
            "end" => BbTime.now(),
            "nap" => nap
        }, cb.method(:respond));
    }

    // ------------------------------------------------------------------ //
    // Tummy time
    // ------------------------------------------------------------------ //

    function saveTummyFromTimer() as Void {
        if (!configCheck("Tummy time")) { return; }
        var cb = new TimerSaveCallback("tummy");
        BbApi.post("/api/tummy-times/", {
            "timer" => runningTimer("tummy")
        }, cb.method(:respond));
    }

    function saveTummyInstant(seconds as Number) as Void {
        if (!configCheck("Tummy time")) { return; }
        var cb = new SaveCallback("Tummy time");
        BbApi.post("/api/tummy-times/", {
            "child" => BbApi.childId(),
            "start" => BbTime.secondsAgo(seconds),
            "end" => BbTime.now()
        }, cb.method(:respond));
    }
}

// ---------------------------------------------------------------------- //
// Response callbacks
// ---------------------------------------------------------------------- //

//! Terminal action callback: outcome -> result screen.
class SaveCallback {
    var mLabel;

    function initialize(label as String) {
        mLabel = label;
    }

    function respond(rc as Number, data as Object) as Void {
        var lines = [];
        lines.add(BbFlow.outcomeText(rc, data));
        BbFlow.showOutcome(mLabel, lines);
        BbGlance.refresh(true);   // glance card reflects the action at once
    }
}

//! "Check connection" callback.
//! fired at main-menu depth: push the result on top of the main menu
//! (never switchToView — that would replace the root view).
class PingCallback {
    function respond(rc as Number, data as Object) as Void {
        var lines = [];
        if (rc == 200) {
            lines.add("Connection OK!");
            lines.add("URL + token valid,");
            lines.add("phone path works.");
        } else {
            lines.add(BbFlow.outcomeText(rc, data));
        }
        BbFlow.showResult("Check connection", lines);
    }
}

//! Timer creation callback: store the returned timer id per kind.
class TimerStartCallback {
    var mKind;

    function initialize(kind as String) {
        mKind = kind;
    }

    function respond(rc as Number, data as Object) as Void {
        var lines = [];
        if (rc == 201 && data != null && data instanceof Dictionary
                && data.get("id") != null) {
            BbFlow.setRunningTimer(mKind, data.get("id"));
            lines.add("Timer started!");
            lines.add("Stop from the menu");
            lines.add("when done.");
        } else {
            if (rc >= 400) {
                BbFlow.clearRunningTimer(mKind);
            }
            lines.add(BbFlow.outcomeText(rc, data));
        }
        BbFlow.showOutcome(BbFlow.kindLabel(mKind), lines);
        BbGlance.refresh(true);
    }
}

//! Timer consumption callback ("stop & save").
//! The duration entry uses the timer's server-side times and deletes the
//! timer. Local bookkeeping:
//!   - success / 4xx: clear the record (timer is gone or broken)
//!   - network-level failure (rc < 0): timer probably still running -> keep it
class TimerSaveCallback {
    var mKind;

    function initialize(kind as String) {
        mKind = kind;
    }

    function respond(rc as Number, data as Object) as Void {
        if (rc == 201 || rc >= 400) {
            BbFlow.clearRunningTimer(mKind);
        }
        var lines = [];
        lines.add(BbFlow.outcomeText(rc, data));
        BbFlow.showOutcome(BbFlow.kindLabel(mKind), lines);
        BbGlance.refresh(true);
    }
}

//! "Discard timer" callback.
class DiscardCallback {
    function respond(rc as Number, data as Object) as Void {
        var lines = [];
        if (rc == 204) {
            lines.add("Timer discarded");
            lines.add("(no entry logged)");
        } else {
            lines.add(BbFlow.outcomeText(rc, data));
        }
        BbFlow.showOutcome("Timers", lines);
        BbGlance.refresh(true);
    }
}
