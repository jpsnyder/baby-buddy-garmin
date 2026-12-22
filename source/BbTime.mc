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

    //! Safety margin (seconds) stamped behind the watch clock on quick-log
    //! saves. Baby Buddy rejects any timestamp in the future *of the server's
    //! own clock* ("Date/time can not be in the future.", HTTP 400) and a
    //! watch clock can easily run a second or more ahead (after an app
    //! update/reboot before it re-syncs time with the phone, NTP differences,
    //! manual time set). Backdating by a fixed margin makes client "now"
    //! saves immune to watch-ahead skew; a <=30s shift is invisible in
    //! practice (Baby Buddy renders times to the minute).
    const QuickLogLag = 30;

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

    //! "Now" as seen by the server-safe side of the check: QuickLogLag
    //! seconds in the past. All quick-log stamps (start/end/time) use this.
    function nowSafe() as String {
        return secondsAgo(QuickLogLag);
    }

    function pad(n as Number) as String {
        return n.format("%02d");
    }
}
