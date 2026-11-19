using Toybox.Lang;

//! Build identity + runtime constants, stamped into the splash screen so the
//! running build can be verified at a glance.
module Bb {
    const VERSION = "1.0.0";

    //! Max timers shown in the Timers list (matches ?limit=10 in the API).
    const MaxTimerItems = 10;

    //! Static item symbols for the Timers list (positional; legacy Menu on
    //! this firmware cannot resolve dynamic or numeric item ids).
    const TimerSymbols = [:t0, :t1, :t2, :t3, :t4, :t5, :t6, :t7, :t8, :t9];
}
