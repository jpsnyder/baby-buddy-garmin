# Baby Buddy for Garmin Connect IQ

Log feedings, diaper changes, sleeps, tummy time, and pumping sessions to a
self-hosted [Baby Buddy](https://github.com/babybuddy/babybuddy) server,
straight from the wrist. There is no official Baby Buddy watch app — this is
the first one with server-side timers that stay visible to the Baby Buddy
mobile apps.

**Install:** [Baby Buddy in the Garmin Connect IQ Store](https://apps.garmin.com/en-US/apps/5d1902e3-f634-4a21-9be8-92afcb9562e1)

Compatible devices: Forerunner 255 / 255 Music / 255S / 255S Music, Venu 4
(41 mm and 45 mm), Venu 2S, D2 Air.

## Features

- **Live glance card** — your running timers with server-side elapsed time,
  refreshed whenever you open the app or complete an action
- **Activity timers** — feedings, sleep, tummy time, pumping: start/stop on
  the wrist, exact times resolved server-side; timers started here are
  visible in the Baby Buddy Android app (structured
  `<Activity>-BBapp:<n>` names), and timers started in the iOS companion
  app (`Feeding`, `Sleep`, `Tummy time`, `Pumping`) are shown here too
- **Quick logs** — diaper changes (wet/solid/both) and instant entries for
  all activity types, including amount pickers in oz
- **History timeline** — the newest entries of every type merged into one
  newest-first list, with a detail screen per entry
- **Auto-return** — every action lands you back on the main menu (results
  self-dismiss ~3 s)
- **Connection check** — a harmless probe with plain-language error reporting
  (-2 phone unreachable, -3 timeout, -1001 cert, 400 field errors,…)

Data path: `watch → paired phone (Garmin Connect) → HTTPS → your Baby Buddy
server`. Garmin hosts nothing; the app stores no data except its own settings.

## Setup (per watch)

1. Install from the store (link above) — or build your own from source
   (below).
2. Get an API token: Baby Buddy web UI → **User Settings → API Key**.
3. In the **Garmin Connect phone app**: Devices → your watch → Connect IQ
 Apps → Baby Buddy → Settings — enter
   - **Baby Buddy URL**: `https://your-server` (https required, no trailing
     slash), the **API token**, and the numeric **child id**.

Self-signed certificates fail on device (`-1001`); use Let's Encrypt or a
reverse proxy with a valid chain.

## Building from source

1. Install the [Connect IQ SDK](https://developer.garmin.com/connect-iq/sdk/)
   plus your device product (add `venu441mm`/`venu445mm` for Venu 4,
   `venu2s` for Venu 2S).
2. Generate a developer key (VS Code → Command Palette → Monkey C: Generate
   Developer Key → save as `devkey/developer_key.pem`).
3. Build and run in the simulator:

   ```bash
   SDK=/path/to/connectiq-sdk/bin
   $SDK/monkeyc -f monkey.jungle -y devkey/developer_key.pem \
       -w -o bin/babybuddy.prg -d fr255
   $SDK/monkeydo bin/babybuddy.prg fr255
   ```

Property defaults in `resources/settings/properties.xml` are **empty on
purpose** — never put a real URL or token there; they are configured
per-installation through the phone.

## Runtime notes (Connect IQ 5.2.0-era firmware)

Hard-won constraints baked into this codebase; each one caused a real crash:

| Rule | Why |
|---|---|
| Only `equals`/`length`/numeric `substring` on strings | `split`, `find`, `startsWith`/`endsWith` are unavailable/unreliable at this runtime level |
| No `Application.Properties` reads in the glance process | hard VM fault (Illegal Access) — not catchable; glance data crosses via `Application.Storage` |
| No view pushes from `Toybox.Timer` callbacks | crashes the app; `popView` from a timer callback *is* safe and powers the 3 s auto-return |
| Menu2 items need static positional symbols | dynamic/numeric ids don't dispatch on this firmware (`:t0…`, `:h0…` tables) |
| `switchToView` replaces the top view | used to keep the stack at `[main menu → current]`, so Back always returns to the menu |
| No `:responseType` on DELETE | empty 204 bodies produce spurious `-400` errors otherwise |

## Project layout

```
manifest.xml                       app id, products, Communications permission
monkey.jungle                      build config
source/
  BabyBuddyApp.mc                  app entry + root menu + glance view
  BbApi.mc                         makeWebRequest client (Token auth)
  BbFlow.mc                        event flows, callbacks, timer bookkeeping
  BbMenus.mc                       menu screens, timer list, quick-log chains
  BbViews.mc                       result view (auto-return timer), wait views
  BbGlance.mc                      glance-card data (Storage snapshot)
  BbHistory.mc                     merged History timeline + detail screens
  BbTime.mc                        UTC ISO 8601 timestamps
  BbVersion.mc                     build identity
resources/
  strings/ settings/ drawables/    strings, property defs, launcher icons
resources-icons-*/                 per-device icon sizes (FR255, Venu 4)
store-assets/                      store cover + screenshots
docs/api-notes.md                  API contract notes (recon findings)
tools/api-recon.sh                 OPTIONS recon for your instance
tools/babybuddy_backup.sh          full-JSON server backup helper
tools/gen_launcher_icon.py         stdlib-only icon generator
```

## Troubleshooting

| Symptom | Likely cause |
|---|---|
| Phone not reachable (-2) | Connect app signed out / killed by battery optimization |
| Timeout (-3) | phone offline, or server unreachable |
| HTTPS cert problem (-1001) | self-signed/expired certificate |
| Bad API token | token wrong or rotated |
| Rejected (400) printing `field: …` | payload mismatch — see `docs/api-notes.md`, re-run recon |
| Rejected (400) `time/start: Date/time can not be in the future.` | watch clock ahead of the server (after reboot/update before it re-syncs time). Fixed in v1.0.3+: quick-log stamps are backdated 30 s (`BbTime.QuickLogLag`). Also sync the watch time from the Connect app |
| Works in simulator, fails on device | simulator reaches the network directly; device traffic must traverse the phone |

## Support

Bugs and feature requests are tracked on GitHub:
[jpsnyder/baby-buddy-garmin/issues](https://github.com/jpsnyder/baby-buddy-garmin/issues).
When reporting a problem, include your watch model, firmware version, and any
error text shown on the device.

## License

MIT — see [LICENSE](LICENSE.md).
