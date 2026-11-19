import Toybox.System;
import Toybox.WatchUi;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Timer;

//! Result screen: a title plus a few centered lines (status feedback).
//! AUTO-RETURN: the view arms a one-shot timer (~3 s) that pops it, landing
//! directly on the main menu. Any early close (back/select) stops the timer
//! first so the pop can never fire after the view is gone. Detail-style
//! screens (History) disable the auto-pop with setAutoPop(false).
class ResultView extends WatchUi.View {
    var mTitle;
    var mLines;
    var mAuto as Toybox.Timer.Timer;
    var mArmed = false;
    var mWantAuto = true;

    function initialize(title as String, lines as Array<String>) {
        View.initialize();
        mTitle = title;
        mLines = lines;
        mAuto = new Toybox.Timer.Timer();
    }

    //! Detail screens: keep the screen up until the user backs out.
    function setAutoPop(on as Boolean) as Void {
        mWantAuto = on;
    }

    //! Fires after the display delay: one pop removes this result and
    //! returns to whatever sits beneath it (always the main menu).
    function onTick() as Void {
        System.println("[BB] auto-pop fires");
        WatchUi.popView(WatchUi.SLIDE_DOWN);
    }

    function stopTimer() as Void {
        mAuto.stop();
    }

    function onUpdate(dc as Graphics.Dc) as Void {
        if (!mArmed && mWantAuto) {
            mArmed = true;
            mAuto.start(method(:onTick), 3000, false);
            System.println("[BB] result armed (3s)");
        }
        dc.setClip(0, 0, dc.getWidth(), dc.getHeight());
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_BLACK);
        dc.clear();
        var w = dc.getWidth();
        var h = dc.getHeight();
        var titleFont = Graphics.FONT_MEDIUM;
        dc.drawText(w / 2, h / 4, titleFont, mTitle,
            Graphics.TEXT_JUSTIFY_CENTER);
        var y = h / 2 - 14;
        for (var i = 0; i < mLines.size(); i += 1) {
            dc.drawText(w / 2, y, Graphics.FONT_SMALL, mLines[i],
                Graphics.TEXT_JUSTIFY_CENTER);
            y += 32;
        }
    }
}

//! Companion: back/select/menu close the result screen (timer stopped
//! first so the auto-pop never fires on the wrong view).
class ResultDelegate extends WatchUi.BehaviorDelegate {
    var mView as ResultView;

    function initialize(view as ResultView) {
        BehaviorDelegate.initialize();
        mView = view;
    }
    function onSelect() as Boolean {
        mView.stopTimer();
        WatchUi.popView(WatchUi.SLIDE_DOWN);
        return true;
    }
    function onMenu() as Boolean {
        mView.stopTimer();
        WatchUi.popView(WatchUi.SLIDE_DOWN);
        return true;
    }
    function onBack() as Boolean {
        System.println("[BB] result closed (back)");
        mView.stopTimer();
        return false;   // system performs the pop
    }
}

//! ROOT wait screen of the widget: status line; the running-timer list is
//! fetched once per show (initial load, and every return from a pushed view)
//! and pushed on top as a legacy menu by the BbFlow callback.
class BbWaitView extends WatchUi.View {
    var mMsg;
    var mFetched = false;
    var mDoFetch;

    function initialize(msg as String, doFetch as Boolean) {
        View.initialize();
        mMsg = msg;
        mDoFetch = doFetch;
    }

    function onShow() as Void {
        mFetched = false;
    }

    function onUpdate(dc as Graphics.Dc) as Void {
        dc.setClip(0, 0, dc.getWidth(), dc.getHeight());
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_BLACK);
        dc.clear();
        dc.drawText(dc.getWidth() / 2, dc.getHeight() / 2, Graphics.FONT_SMALL,
            mMsg, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
        if (mDoFetch && !mFetched) {
            mFetched = true;
            BbFlow.fetchTimers();
        }
    }
}

//! Root companion: buttons re-fetch; BACK is left to the system (exits).
class BbRootDelegate extends WatchUi.BehaviorDelegate {
    function initialize() {
        BehaviorDelegate.initialize();
    }
    function onSelect() as Boolean {
        BbFlow.fetchTimers();
        return true;
    }
    function onMenu() as Boolean {
        BbFlow.fetchTimers();
        return true;
    }
    function onPreviousPage() as Boolean {
        BbFlow.fetchTimers();
        return true;
    }
    function onNextPage() as Boolean {
        BbFlow.fetchTimers();
        return true;
    }
}

//! Transient wait screen companion: swallows everything, nothing refetches.
class BbQuietDelegate extends WatchUi.BehaviorDelegate {
    function initialize() {
        BehaviorDelegate.initialize();
    }
    function onSelect() as Boolean { return true; }
    function onMenu() as Boolean { return true; }
    function onPreviousPage() as Boolean { return true; }
    function onNextPage() as Boolean { return true; }
}
