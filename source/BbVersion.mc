using Toybox.Lang;

//! Build identity + runtime constants, stamped into the splash screen so the
//! running build can be verified at a glance.
module Bb {
    const VERSION = "1.0.0";

    //! Max timers shown in the Timers list (matches ?limit=5 in the API).
    const MaxTimerItems = 5;

    //! Static item symbols for the Timers list (positional; legacy Menu on
    //! this firmware cannot resolve dynamic or numeric item ids).
    const TimerSymbols = [:t0, :t1, :t2, :t3, :t4];

    //! Max history rows shown in the merged timeline.
    const MaxHistoryItems = 12;

    //! Static item symbols for the History list.
    const HistorySymbols = [:h0, :h1, :h2, :h3, :h4, :h5, :h6, :h7, :h8, :h9, :h10, :h11];
}
