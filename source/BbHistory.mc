import Toybox.Application;
import Toybox.System;
import Toybox.WatchUi;
import Toybox.Time;
import Toybox.Lang;

//! History timeline: the newest entries of all five kinds merged into a
//! single newest-first list. Five parallel GETs (?limit=8&ordering=-start,
//! shapes verified against the live server); a per-kind response class
//! funnels into the module, and the final response merges and shows.
//!
//! View-stack contract: open() pushes the "Loading..." wait (depth 2);
//! finish() switchToView's the timeline over it; selecting a row
//! switchToView's its detail screen over the list; back walks the chain
//! naturally (detail -> list -> main menu).
//!
//! Parsing uses only equals/substring/toNumber and the proven elapsedSafe
//! helper - no 5.2.0-sensitive string APIs, no dynamic menu symbols.

module BbHistory {

    // Parallel rows: numeric sort key, menu label, "MM-DD HH:MM" stamp,
    // detail text, kind word. Null until open(); reassigned on each fetch.
    var mKeys = null;
    var mLabels = null;
    var mWhens = null;
    var mDetails = null;
    var mWords = null;
    var mPending = 0;
    var mErrors = 0;
    var mLastRc = 200;

    //! Entry point from the main menu: guard config, push wait, fan out.
    function open() as Void {
        if (!BbFlow.configCheck("History")) { return; }
        WatchUi.pushView(new BbWaitView("Loading...", false),
            new BbQuietDelegate(), WatchUi.SLIDE_IMMEDIATE);
        reset();
        mPending = 5;
        var child = "child=" + BbApi.childId();
        BbApi.get("/api/feedings/?limit=8&ordering=-start&" + child,
            (new KindResponse(1)).method(:respond));
        BbApi.get("/api/changes/?limit=8&ordering=-start&" + child,
            (new KindResponse(2)).method(:respond));
        BbApi.get("/api/sleep/?limit=8&ordering=-start&" + child,
            (new KindResponse(3)).method(:respond));
        BbApi.get("/api/tummy-times/?limit=8&ordering=-start&" + child,
            (new KindResponse(4)).method(:respond));
        BbApi.get("/api/pumping/?limit=8&ordering=-start&" + child,
            (new KindResponse(5)).method(:respond));
    }

    function reset() as Void {
        mKeys = [];
        mLabels = [];
        mWhens = [];
        mDetails = [];
        mWords = [];
        mPending = 0;
        mErrors = 0;
        mLastRc = 200;
    }

    //! One kind's response landed: absorb (or count the error) and merge
    //! when the last of the five is in.
    function absorb(kind as Number, rc as Number, data) as Void {
        if (rc == 200 && data != null && data instanceof Dictionary) {
            parse(kind, data);
        } else {
            mErrors += 1;
            mLastRc = rc;
        }
        mPending -= 1;
        if (mPending <= 0) {
            finish();
        }
    }

    function parse(kind as Number, data) as Void {
        var results = data.get("results");
        if (results == null || !(results instanceof Array)) { return; }
        var now = Time.Gregorian.info(Time.now(), Time.FORMAT_SHORT);
        var today = BbTime.pad(now.month) + "-" + BbTime.pad(now.day);
        var field = (kind == 2) ? "time" : "start";
        for (var i = 0; i < results.size(); i += 1) {
            var r = rowFor(kind, results[i], field, today);
            if (r != null) {
                mKeys.add(r[0]);
                mLabels.add(r[1]);
                mWhens.add(r[2]);
                mDetails.add(r[3]);
                mWords.add(r[4]);
            }
        }
    }

    //! One server entry -> [key, label, when, detail, word] or null.
    //! Server stamps are local time with offset ("2026-11-18T10:23:41-05:00"),
    //! so wall-clock fields are direct substring crops.
    function rowFor(kind, entry, field, today) {
        if (!(entry instanceof Dictionary)) { return null; }
        var raw = entry.get(field);
        if (raw == null) { return null; }
        var s = raw.toString();
        if (s.length() < 16) { return null; }
        var dateStr = s.substring(5, 10);
        var timeStr = s.substring(11, 16);
        var mon = s.substring(5, 7).toNumber();
        var day = s.substring(8, 10).toNumber();
        var hh = s.substring(11, 13).toNumber();
        var mm = s.substring(14, 16).toNumber();
        var key = (mon * 100 + day) * 10000 + hh * 100 + mm;
        var when = dateStr.equals(today) ? timeStr : dateStr + " " + timeStr;
        var word = "";
        var sum = "";
        var det = "";
        if (kind == 1) {
            word = "Feeding";
            var method = entry.get("method");
            var amount = entry.get("amount");
            sum = (method == null ? "" : method.toString());
            if (amount != null) { sum = sum + " " + amtShort(amount) + "oz"; }
            var j = join3(entry.get("type"), method, amount);
            det = (j.length() > 0 ? j + ", " : "")
                + BbMenus.elapsedSafe(entry.get("duration"));
        } else if (kind == 2) {
            word = "Diaper";
            var wet = entry.get("wet");
            var solid = entry.get("solid");
            sum = wet ? (solid ? "wet+solid" : "wet") : (solid ? "solid" : "");
            det = sum;
        } else if (kind == 3) {
            word = "Sleep";
            var dur = BbMenus.elapsedSafe(entry.get("duration"));
            sum = dur.length() > 5 ? dur.substring(0, 5) : dur;
            det = (entry.get("nap") ? "nap, " : "night, ") + dur;
        } else if (kind == 4) {
            word = "Tummy time";
            var dur2 = BbMenus.elapsedSafe(entry.get("duration"));
            sum = dur2;
            det = dur2;
        } else {
            word = "Pumping";
            var dur3 = BbMenus.elapsedSafe(entry.get("duration"));
            var amount2 = entry.get("amount");
            sum = (amount2 == null ? "" : amtShort(amount2) + "oz ") + dur3;
            det = (amount2 == null ? "no amount" : amtShort(amount2) + " oz")
                + ", " + dur3;
        }
        var label = word.substring(0, 1) + " " + when;
        if (sum.length() > 0) { label = label + " " + sum; }
        return [key, label, when, det, word];
    }

    //! "4.0" -> "4", "4.5" -> "4.5" (compact row amounts).
    function amtShort(amount) as String {
        var s = amount.format("%.1f");
        var n = s.length();
        if (n >= 2 && s.substring(n - 2, n).equals(".0")) {
            s = s.substring(0, n - 2);
        }
        return s;
    }

    //! "type, method, amount" with null-safe commas.
    function join3(type, method, amount) as String {
        var out = "";
        if (type != null) { out = type.toString(); }
        if (method != null) {
            out = out.length() > 0 ? out + ", " + method.toString()
                : method.toString();
        }
        if (amount != null) {
            out = out.length() > 0 ? out + ", " + amtShort(amount) + " oz"
                : amtShort(amount) + " oz";
        }
        return out;
    }

    //! Last response: sort the pool newest-first and show up to 12 rows.
    function finish() as Void {
        sortDesc();
        if (mLabels.size() == 0) {
            var lines = mErrors >= 5 ? ["Request failed (" + mLastRc + ")"]
                : ["No entries."];
            BbFlow.showOutcome("History", lines);
            return;
        }
        var n = mLabels.size() < 12 ? mLabels.size() : 12;
        var labels = [];
        var details = [];
        var whens = [];
        var words = [];
        for (var i = 0; i < n; i += 1) {
            labels.add(mLabels[i]);
            details.add(mDetails[i]);
            whens.add(mWhens[i]);
            words.add(mWords[i]);
        }
        var menu = new WatchUi.Menu();
        menu.setTitle("History");
        var syms = [:h0, :h1, :h2, :h3, :h4, :h5, :h6, :h7, :h8, :h9, :h10, :h11];
        for (var i = 0; i < n; i += 1) {
            menu.addItem(labels[i], syms[i]);
        }
        WatchUi.switchToView(menu,
            new HistorySelectHandler(details, whens, words), WatchUi.SLIDE_UP);
    }

    //! Insertion sort, newest first; swaps all four parallel arrays.
    function sortDesc() as Void {
        for (var i = 1; i < mKeys.size(); i += 1) {
            var k = mKeys[i];
            var l = mLabels[i];
            var w = mWhens[i];
            var d = mDetails[i];
            var wd = mWords[i];
            var j = i - 1;
            while (j >= 0 && mKeys[j] < k) {
                mKeys[j + 1] = mKeys[j];
                mLabels[j + 1] = mLabels[j];
                mWhens[j + 1] = mWhens[j];
                mDetails[j + 1] = mDetails[j];
                mWords[j + 1] = mWords[j];
                j -= 1;
            }
            mKeys[j + 1] = k;
            mLabels[j + 1] = l;
            mWhens[j + 1] = w;
            mDetails[j + 1] = d;
            mWords[j + 1] = wd;
        }
    }
}

//! One endpoint's response callback: remembers which kind it served so the
//! module can parse the right shape. One instance per fired request.
class KindResponse {
    var mKind;
    function initialize(kind as Number) {
        mKind = kind;
    }
    function respond(rc as Number, data as Object) as Void {
        BbHistory.absorb(mKind, rc, data);
    }
}

//! Timeline row select: shows the entry's detail screen on top of the
//! timeline list (switchToView; back returns to the list).
class HistorySelectHandler extends WatchUi.MenuInputDelegate {
    var mDetails;
    var mWhens;
    var mWords;
    function initialize(details, whens, words) {
        MenuInputDelegate.initialize();
        mDetails = details;
        mWhens = whens;
        mWords = words;
    }
    function onMenuItem(item) as Void {
        var syms = [:h0, :h1, :h2, :h3, :h4, :h5, :h6, :h7, :h8, :h9, :h10, :h11];
        for (var i = 0; i < syms.size() && i < mDetails.size(); i += 1) {
            if (syms[i] == item) {
                var view = new ResultView(mWords[i],
                    [mWhens[i], mDetails[i]]);
                view.setAutoPop(false);
                WatchUi.switchToView(view, new ResultDelegate(view),
                    WatchUi.SLIDE_UP);
                return;
            }
        }
    }
}
