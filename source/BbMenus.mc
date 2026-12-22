import Toybox.System;
import Toybox.WatchUi;
import Toybox.Lang;
import Toybox.Timer;
import Toybox.Graphics;

//! Menu layer v8 — final structure:
//!   MAIN MENU (static): Timer / Log / History / Check Connection
//!   Timer  -> GET /api/timers/, mapped timers only, select = Save/Discard
//!   Log    -> per-activity: Start timer / Log now (start = end = now)
//!   History-> placeholder
//!   Check Connection -> GET probe
//!
//! Runtime constraints honored (each was a verified crash on CIQ 5.2.0):
//! only equals/length/numeric-substring on strings; no split/find; actions
//! synchronous; dynamic lists use static positional symbols.

class BbMenuDelegate extends WatchUi.MenuInputDelegate {
    var mHandler;

    function initialize(handler) {
        MenuInputDelegate.initialize();
        mHandler = handler;
    }

    function onMenuItem(item) as Void {
        System.println("[BB] menu select: " + item.toString());
        // let the base handle system pseudo-items (e.g. back) first, then
        // our handler acts on items it recognizes
        MenuInputDelegate.onMenuItem(item);
        mHandler.onSelectItem(item);
    }
}

module BbMenus {

    //! Kind index from a timer name (EXACT matches only): 1=Feeding,
    //! 2=Sleep, 3=Tummy, 4=Pumping, 0=unknown. One .equals per check so
    //! every accepted name reads as a single line. The -BBapp:<n> names are
    //! what this app starts; the capitalized plain names are what the iOS
    //! companion app and the web UI start; the lowercase plain names are
    //! the legacy Android/server-readable forms; "Sleeping" is accepted as
    //! a common sleep-timer display name.
    function timerKindFromName(name) as Number {
        if (name == null) { return 0; }
        var n = name.toString();
        if (n.equals("Feeding-BBapp:1")) { return 1; }
        if (n.equals("feeding-bbapp:1")) { return 1; }
        if (n.equals("Sleep-BBapp:2")) { return 2; }
        if (n.equals("sleep-bbapp:2")) { return 2; }
        if (n.equals("Tummy-BBapp:3")) { return 3; }
        if (n.equals("tummy-bbapp:3")) { return 3; }
        if (n.equals("Pumping-BBapp:4")) { return 4; }
        if (n.equals("pumping-bbapp:4")) { return 4; }
        if (n.equals("Feeding")) { return 1; }
        if (n.equals("feeding")) { return 1; }
        if (n.equals("Sleep")) { return 2; }
        if (n.equals("sleep")) { return 2; }
        if (n.equals("Sleeping")) { return 2; }
        if (n.equals("sleeping")) { return 2; }
        if (n.equals("Tummy time")) { return 3; }
        if (n.equals("tummy time")) { return 3; }
        if (n.equals("Tummy Time")) { return 3; }
        if (n.equals("Pumping")) { return 4; }
        if (n.equals("pumping")) { return 4; }
        return 0;
    }

    function shortKind(idx as Number) as String {
        if (idx == 1) { return "Feeding"; }
        if (idx == 2) { return "Sleeping"; }
        if (idx == 3) { return "Tummy time"; }
        return "Pumping";
    }

    //! Elapsed from server duration ("HH:MM:SS.ffffff"): numeric substring
    //! + zero-hour strip ("00:44:16" -> "44:16"). Proven safe on 5.2.0.
    function elapsedSafe(dur) as String {
        if (dur == null) { return "?"; }
        var s = dur.toString();
        var out = (s.length() > 8) ? s.substring(0, 8) : s;
        if (out.length() == 8) {
            var pre = out.substring(0, 3);
            if (pre.equals("00:")) {
                out = out.substring(3, out.length());
            }
        }
        return out;
    }

    //! Static list builder (labels + symbol ids).
    function pushList(title as String, handler, labels as Array<String>,
            symbols as Array) as Void {
        var menu = new WatchUi.Menu();
        menu.setTitle(title);
        for (var i = 0; i < labels.size(); i += 1) {
            menu.addItem(labels[i], symbols[i]);
        }
        WatchUi.pushView(menu, new BbMenuDelegate(handler), WatchUi.SLIDE_UP);
    }

    //! Same list builder, but REPLACES the current chain menu instead of
    //! stacking. Every step from the second level on uses this, so the view
    //! stack never grows past [main menu -> current view]: back (and the
    //! result auto-pop) always returns straight to the main menu.
    function switchList(title as String, handler, labels as Array<String>,
            symbols as Array) as Void {
        var menu = new WatchUi.Menu();
        menu.setTitle(title);
        for (var i = 0; i < labels.size(); i += 1) {
            menu.addItem(labels[i], symbols[i]);
        }
        WatchUi.switchToView(menu, new BbMenuDelegate(handler),
            WatchUi.SLIDE_UP);
    }

    //! Dynamic server-timer list: replaces the transient wait screen
    //! (switchToView keeps the stack [main menu -> timers list]).
    function pushTimerList(tids as Array, kinds as Array,
            labels as Array<String>) as Void {
        var menu = new WatchUi.Menu();
        menu.setTitle("Timers");
        var syms = $.Bb.TimerSymbols;
        for (var i = 0; i < labels.size(); i += 1) {
            menu.addItem(labels[i], syms[i]);
        }
        WatchUi.switchToView(menu, new TimerSelectHandler(tids, kinds),
            WatchUi.SLIDE_UP);
    }

    function pushMain() as Void {
        pushList("Baby Buddy", new MainMenuHandler(),
            ["Log", "Timers", "History", "Check Connection"],
            [:log, :timers, :history, :ping]);
    }

    function pushTimersView() as Void {
        // BbWaitView fetches once on its first onUpdate; calling fetchTimers
        // here too would fire two concurrent requests and switchToView the
        // timer list twice, causing the visible stutter/reload.
        WatchUi.pushView(new BbWaitView("Timers...", true), new BbQuietDelegate(),
            WatchUi.SLIDE_IMMEDIATE);
    }

    function pushLog() as Void {
        pushList("Log", new LogMenuHandler(),
            ["Feeding", "Pumping", "Sleep", "Tummy time", "Diaper"],
            [:feedkind, :pumpkind, :sleepkind, :tummykind, :diaperkind]);
    }

    //! Amount from a static symbol id. withNull: include the :an option.
    function amountForId(id, withNull as Boolean) {
        if (id == :an && withNull) { return null; }
        var amount = null;
        if (id == :a10) { amount = 1.0; }
        else if (id == :a15) { amount = 1.5; }
        else if (id == :a20) { amount = 2.0; }
        else if (id == :a25) { amount = 2.5; }
        else if (id == :a30) { amount = 3.0; }
        else if (id == :a35) { amount = 3.5; }
        else if (id == :a40) { amount = 4.0; }
        else if (id == :a45) { amount = 4.5; }
        else if (id == :a50) { amount = 5.0; }
        else if (id == :a60) { amount = 6.0; }
        return amount;
    }

    function pushHistory() as Void {
        BbHistory.open();
    }

    function pushDiaper() as Void {
        switchList("Diaper", new DiaperMenuHandler(),
            ["Wet", "Solid", "Wet + solid"],
            [:wet, :solid, :both]);
    }

    // ------------------------------------------------------------------ //
    // Per-kind Log menus (both options wherever applicable)
    // ------------------------------------------------------------------ //

    function pushKindLog(kindIndex as Number) as Void {
        if (kindIndex == 1) {
            switchList("Feeding", new FeedLogHandler(),
                ["Start timer", "Log without timer"],
                [:starttimer, :lognow]);
        } else if (kindIndex == 2) {
            switchList("Sleep", new SleepLogHandler(kindIndex),
                ["Start timer", "Log without timer"],
                [:starttimer, :lognow]);
        } else if (kindIndex == 3) {
            switchList("Tummy time", new SleepLogHandler(kindIndex),
                ["Start timer", "Log without timer"],
                [:starttimer, :lognow]);
        } else {
            switchList("Pumping", new SleepLogHandler(kindIndex),
                ["Start timer", "Log without timer"],
                [:starttimer, :lognow]);
        }
    }

    //! Server-timer select: kind known from the structured name ->
    //! "Save timer?" continues per-kind questions; Discard DELETEs.
    function pushTimerSaveKind(timerId, kindIndex as Number) as Void {
        switchList("Save timer?", new TimerSaveChoiceHandler(timerId, kindIndex),
            ["Save timer", "Discard timer"],
            [:save, :discard]);
    }

    function pushFeedTypeForTimer(timerId) as Void {
        switchList("Feed type", new TimerFeedTypeHandler(timerId),
            ["breast milk", "formula", "fortified breast milk", "solid food"],
            [:breast, :formula, :fortified, :solidfood]);
    }

    function pushSleepKindForTimer(timerId) as Void {
        switchList("Sleep as", new TimerSleepKindHandler(timerId),
            ["Nap", "Night sleep"],
            [:nap, :night]);
    }

    function pushFeedMethodTimer(type as String, timerId) as Void {
        switchList("Method", new TimerFeedMethodHandler(timerId, type),
            ["bottle", "left breast", "right breast", "both breasts", "parent fed", "self fed"],
            [:bottle, :leftbreast, :rightbreast, :bothbreasts, :parentfed, :selffed]);
    }

    //! Amount menu (oz presets; "No amount" = null). timerId present in the
    //! timer chain, absent for quick-logs.
    function pushFeedAmountForTimer(type as String, method as String, timerId) as Void {
        switchList("Amount", new FeedAmountForTimerHandler(timerId, type, method),
            ["No amount", "1 oz", "1.5 oz", "2 oz", "2.5 oz", "3 oz",
             "3.5 oz", "4 oz", "4.5 oz", "5 oz", "6 oz"],
            [:an, :a10, :a15, :a20, :a25, :a30, :a35, :a40, :a45, :a50, :a60]);
    }

    function pushFeedAmountNow(type as String, method as String) as Void {
        switchList("Amount", new FeedAmountNowHandler(type, method),
            ["No amount", "1 oz", "1.5 oz", "2 oz", "2.5 oz", "3 oz",
             "3.5 oz", "4 oz", "4.5 oz", "5 oz", "6 oz"],
            [:an, :a10, :a15, :a20, :a25, :a30, :a35, :a40, :a45, :a50, :a60]);
    }

    function pushPumpAmountNow() as Void {
        switchList("Amount", new PumpingNowHandler(),
            ["No amount", "1 oz", "1.5 oz", "2 oz", "2.5 oz", "3 oz",
             "4 oz", "5 oz", "6 oz", "8 oz", "10 oz"],
            [:an, :p10, :p15, :p20, :p25, :p30, :p40, :p50, :p60, :p80, :p100]);
    }

    function pushPumpAmountForTimer(timerId) as Void {
        switchList("Amount", new PumpAmountForTimerHandler(timerId),
            ["No amount", "1 oz", "1.5 oz", "2 oz", "2.5 oz", "3 oz",
             "4 oz", "5 oz", "6 oz", "8 oz", "10 oz"],
            [:an, :p10, :p15, :p20, :p25, :p30, :p40, :p50, :p60, :p80, :p100]);
    }

    function pushSleepNow() as Void {
        switchList("Sleep now", new SleepNowHandler(),
            ["Nap", "Night sleep"],
            [:nap, :night]);
    }
}

// ---------------------------------------------------------------------- //
// Root handlers
// ---------------------------------------------------------------------- //

class MainMenuHandler {
    function onSelectItem(id) as Void {
        System.println("[BB] selected " + id.toString());
        if (id == :timers) {
            BbMenus.pushTimersView();
        } else if (id == :log) {
            BbMenus.pushLog();
        } else if (id == :history) {
            BbMenus.pushHistory();
        } else if (id == :ping) {
            BbFlow.ping();
        }
    }
}

//! Timers list: mapped timers only (unknown timers hidden, like the
//! Android app); rows show kind + server-computed elapsed.
class TimersListCallback {
    function respond(rc as Number, data as Object) as Void {
        System.println("[BB] timers respond rc=" + rc);
        if (rc != 200 || data == null || !(data instanceof Dictionary)) {
            BbFlow.showOutcome("Timers", [BbFlow.outcomeText(rc, data)]);
            return;
        }
        // keep the glance card in sync with what the app just fetched
        BbGlance.storeTimers(data);
        var results = data.get("results");
        if (results == null || results.size() == 0) {
            BbFlow.showOutcome("Timers", ["No running timers."]);
            return;
        }
        var labels = [];
        var tids = [];
        var kinds = [];
        var shown = 0;
        for (var i = 0; i < results.size() && shown < $.Bb.MaxTimerItems; i += 1) {
            var tmr = results[i] as Dictionary;
            var nm = tmr.get("name");
            var idx = BbMenus.timerKindFromName(nm);
            if (idx == 0) {
                continue;   // hide unmapped timers
            }
            var label = BbMenus.shortKind(idx) + " ("
                + BbMenus.elapsedSafe(tmr.get("duration")) + ")";
            System.println("[BB] row: " + label);
            labels.add(label);
            tids.add(tmr.get("id"));
            kinds.add(idx);
            shown += 1;
        }
        System.println("[BB] showing " + shown + " of " + results.size() + " timers");
        if (labels.size() == 0) {
            BbFlow.showOutcome("Timers", ["No running timers."]);
            return;
        }
        BbMenus.pushTimerList(tids, kinds, labels);
        System.println("[BB] timers view complete");
    }
}

//! Server-timer selection: Save (per-kind questions) / Discard.
class TimerSelectHandler extends WatchUi.MenuInputDelegate {
    var mTids;
    var mKinds;

    function initialize(tids as Array, kinds as Array) {
        MenuInputDelegate.initialize();
        mTids = tids;
        mKinds = kinds;
    }

    function onMenuItem(item) as Void {
        System.println("[BB] timer select: " + item.toString());
        var syms = $.Bb.TimerSymbols;
        for (var i = 0; i < syms.size() && i < mTids.size(); i += 1) {
            if (syms[i] == item) {
                BbMenus.pushTimerSaveKind(mTids[i], mKinds[i]);
                return;
            }
        }
    }
}

//! Save or discard; Save continues per-kind questions with the timer id.
class TimerSaveChoiceHandler {
    var mTimerId;
    var mKind;
    function initialize(timerId, kind) {
        mTimerId = timerId;
        mKind = kind;
    }
    function onSelectItem(id) as Void {
        if (id == :save) {
            if (mKind == 1) {
                BbMenus.pushFeedTypeForTimer(mTimerId);
            } else if (mKind == 2) {
                BbMenus.pushSleepKindForTimer(mTimerId);
            } else if (mKind == 4) {
                BbMenus.pushPumpAmountForTimer(mTimerId);
            } else {
                BbFlow.saveTummyTimerId(mTimerId);
            }
        } else {
            BbFlow.discardTimer(mTimerId);
        }
    }
}

class TimerFeedTypeHandler {
    var mTimerId;
    function initialize(timerId) {
        mTimerId = timerId;
    }
    function onSelectItem(id) as Void {
        var type = (id == :breast) ? "breast milk"
            : (id == :formula) ? "formula"
            : (id == :fortified) ? "fortified breast milk" : "solid food";
        BbMenus.pushFeedMethodTimer(type, mTimerId);
    }
}

class TimerFeedMethodHandler {
    var mTimerId;
    var mType;
    function initialize(timerId, type as String) {
        mTimerId = timerId;
        mType = type;
    }
    function onSelectItem(id) as Void {
        var method;
        if (id == :bottle) { method = "bottle"; }
        else if (id == :leftbreast) { method = "left breast"; }
        else if (id == :rightbreast) { method = "right breast"; }
        else if (id == :bothbreasts) { method = "both breasts"; }
        else if (id == :parentfed) { method = "parent fed"; }
        else { method = "self fed"; }
        BbMenus.pushFeedAmountForTimer(mType, method, mTimerId);
    }
}

//! Amount for the timer-based feeding save -> straight to the save.
class FeedAmountForTimerHandler {
    var mTimerId;
    var mType;
    var mMethod;
    function initialize(timerId, type as String, method as String) {
        mTimerId = timerId;
        mType = type;
        mMethod = method;
    }
    function onSelectItem(id) as Void {
        var amount = BbMenus.amountForId(id, true);
        BbFlow.saveFeedingTimerId(mTimerId, mType, mMethod, amount);
    }
}

class TimerSleepKindHandler {
    var mTimerId;
    function initialize(timerId) {
        mTimerId = timerId;
    }
    function onSelectItem(id) as Void {
        BbFlow.saveSleepTimerId(mTimerId, id == :nap);
    }
}

// ---------------------------------------------------------------------- //
// Log-menu handlers
// ---------------------------------------------------------------------- //

class LogMenuHandler {
    function onSelectItem(id) as Void {
        if (id == :feedkind) {
            BbMenus.pushKindLog(1);
        } else if (id == :pumpkind) {
            BbMenus.pushKindLog(4);
        } else if (id == :sleepkind) {
            BbMenus.pushKindLog(2);
        } else if (id == :tummykind) {
            BbMenus.pushKindLog(3);
        } else if (id == :diaperkind) {
            BbMenus.pushDiaper();
        }
    }
}

//! Kind Log menus: Start timer / Log without timer.
 class FeedLogHandler {
    function onSelectItem(id) as Void {
        if (id == :starttimer) {
            BbFlow.startTimer("feeding");
        } else {
            BbMenus.switchList("Feed type", new FeedTypeNowHandler(),
                ["breast milk", "formula", "fortified breast milk", "solid food"],
                [:breast, :formula, :fortified, :solidfood]);
        }
    }
}

 class SleepLogHandler {
    var mKindIndex;
    function initialize(kindIndex as Number) {
        mKindIndex = kindIndex;
    }
    function onSelectItem(id) as Void {
        if (id == :starttimer) {
            BbFlow.startTimer(mKindIndex == 2 ? "sleep" : mKindIndex == 3
                ? "tummy" : "pumping");
        } else if (mKindIndex == 2) {
            BbMenus.switchList("Sleep now", new SleepNowHandler(),
                ["Nap", "Night sleep"], [:nap, :night]);
        } else if (mKindIndex == 3) {
            BbFlow.saveTummyNow();
        } else {
            BbMenus.pushPumpAmountNow();
        }
    }
}

class FeedTypeNowHandler {
    function onSelectItem(id) as Void {
        var type = (id == :breast) ? "breast milk"
            : (id == :formula) ? "formula"
            : (id == :fortified) ? "fortified breast milk" : "solid food";
        BbMenus.switchList("Method", new FeedMethodNowHandler(type),
            ["bottle", "left breast", "right breast", "both breasts", "parent fed", "self fed"],
            [:bottle, :leftbreast, :rightbreast, :bothbreasts, :parentfed, :selffed]);
    }
}

class FeedMethodNowHandler {
    var mType;
    function initialize(type as String) {
        mType = type;
    }
    function onSelectItem(id) as Void {
        var method;
        if (id == :bottle) { method = "bottle"; }
        else if (id == :leftbreast) { method = "left breast"; }
        else if (id == :rightbreast) { method = "right breast"; }
        else if (id == :bothbreasts) { method = "both breasts"; }
        else if (id == :parentfed) { method = "parent fed"; }
        else { method = "self fed"; }
        BbMenus.pushFeedAmountNow(mType, method);
    }
}

class FeedAmountNowHandler {
    var mType;
    var mMethod;
    function initialize(type as String, method as String) {
        mType = type;
        mMethod = method;
    }
    function onSelectItem(id) as Void {
        BbFlow.saveFeedingNow(mType, mMethod, BbMenus.amountForId(id, true));
    }
}

 class SleepNowHandler {
    function onSelectItem(id) as Void {
        BbFlow.saveSleepNow(id == :nap);
    }
}

//! Pumping quick-log: amount -> save (start = end = now).
class PumpingNowHandler {
    function onSelectItem(id) as Void {
        var amount = null;
        if (id == :p10) { amount = 1.0; }
        else if (id == :p15) { amount = 1.5; }
        else if (id == :p20) { amount = 2.0; }
        else if (id == :p25) { amount = 2.5; }
        else if (id == :p30) { amount = 3.0; }
        else if (id == :p40) { amount = 4.0; }
        else if (id == :p50) { amount = 5.0; }
        else if (id == :p60) { amount = 6.0; }
        else if (id == :p80) { amount = 8.0; }
        else if (id == :p100) { amount = 10.0; }
        BbFlow.savePumpingNow(amount);
    }
}

//! Amount for a timer-based pumping save -> stop & save the timer.
class PumpAmountForTimerHandler {
    var mTimerId;
    function initialize(timerId) {
        mTimerId = timerId;
    }
    function onSelectItem(id) as Void {
        var amount = null;
        if (id == :p10) { amount = 1.0; }
        else if (id == :p15) { amount = 1.5; }
        else if (id == :p20) { amount = 2.0; }
        else if (id == :p25) { amount = 2.5; }
        else if (id == :p30) { amount = 3.0; }
        else if (id == :p40) { amount = 4.0; }
        else if (id == :p50) { amount = 5.0; }
        else if (id == :p60) { amount = 6.0; }
        else if (id == :p80) { amount = 8.0; }
        else if (id == :p100) { amount = 10.0; }
        BbFlow.savePumpingTimerId(mTimerId, amount);
    }
}

class DiaperMenuHandler {
    function onSelectItem(id) as Void {
        if (id == :wet) { BbFlow.postDiaper(true, false); }
        else if (id == :solid) { BbFlow.postDiaper(false, true); }
        else if (id == :both) { BbFlow.postDiaper(true, true); }
    }
}
