import Toybox.Time;
import Toybox.Lang;

//! UTC timestamp helpers.
//!
//! All timestamps are serialized as ISO 8601 **UTC with a "Z" suffix**, e.g.
//! "2026-11-06T21:03:12Z". Django/DRF (Baby Buddy) parses the Z offset fine
//! and stores everything in UTC, then renders in the server's timezone, so no
//! local-UTC-offset math is needed on the watch.
//!
//! Verified primitives (in use across public Connect IQ apps):
//!   - Time.now().value()                 -> epoch seconds
//!   - new Time.Moment(epochSeconds)      -> Moment from epoch
//!   - Time.Gregorian.utcInfo(m, FORMAT_SHORT) -> UTC calendar fields
//!   - Number.format("%02d")              -> zero-padded ints
module BbTime {

    //! ISO 8601 UTC for the given epoch seconds.
    function iso(epoch as Number) as String {
        var m = new Time.Moment(epoch);
        var i = Time.Gregorian.utcInfo(m, Time.FORMAT_SHORT);
        return i.year.format("%04d") + "-" + pad(i.month) + "-" + pad(i.day)
            + "T" + pad(i.hour) + ":" + pad(i.min) + ":" + pad(i.sec) + "Z";
    }

    //! ISO 8601 UTC for now.
    function now() as String {
        return iso(Time.now().value());
    }

    //! ISO 8601 UTC for `seconds` before now (quick-log entry starts).
    function secondsAgo(seconds as Number) as String {
        return iso(Time.now().value() - seconds);
    }

    function pad(n as Number) as String {
        return n.format("%02d");
    }
}
