# Baby Buddy API notes (verified against a running instance)

Source of truth: <https://docs.baby-buddy.net/api/> — but per-endpoint truth for
**your** instance is the `OPTIONS` response (it lists required fields and
allowed filter/choice values). Run `tools/api-recon.sh` and record findings
here before trusting the assumptions table below.

## Auth

```
Authorization: Token <per-user key>     # User Settings page in Baby Buddy
Content-Type: application/json          # required for POST/PATCH
```

## Endpoints used by this app

| Endpoint | Purpose | Body shape used |
|---|---|---|
| `GET /api/timers/` | connectivity check (`?limit=1`) | — |
| `POST /api/timers/` | start server-side timer | `{"child": <id>}` |
| `POST /api/changes/` | diaper change | `{"child", "time", "wet", "solid"}` |
| `POST /api/feedings/` | feeding | timer mode: `{"timer", "type", "method"}` · instant: `{"child", "start", "end", "type", "method"}` |
| `POST /api/sleep/` | sleep (note: singular "sleep") | timer mode: `{"timer", "nap"}` · instant: `{"child", "start", "end", "nap"}` |
| `POST /api/tummy-times/` | tummy time | timer mode: `{"timer"}` · instant: `{"child", "start", "end"}` |
| `GET /api/children/` | (manual phase 1 lookup; app takes child id from settings) | — |

`GET` children by slug or id; child `id` is the integer to use in POST bodies.

## Timer field semantics (from the official docs)

For duration endpoints (Feeding, Sleep, Tummy Time), sending `timer: <id>`
instead of `start`/`end` does:

- entry uses the timer's actual `start`/`end` values (the `timer` field
  **always overrides** `child`/`start`/`end` if sent too),
- a running timer is stopped,
- `child` is filled from the timer if it has one,
- the timer is **deleted** on success.

`type` (feeding) and `nap` (sleep) are NOT overridable by the timer, so the
watch still collects them on "stop & save". Success responses are `201`
with the created entry as JSON. Errors are `400` with a per-field error
object (e.g. `{"type": ["This field is required."]}`).

## Assumptions to verify with api-recon.sh

### VERIFIED 2026-11-07 (against real data + live server)

- Feeding `type` values in real data: `"breast milk"` (matches default menu).
- Feeding `method` values in real data: `"bottle"`, `"right breast"` (both in
  the watch menu). Remaining menu choices (`formula`, `left breast`,
  `both breasts`, `parent fed`) still to confirm via OPTIONS — they mirror
  upstream models, low risk.
- `child: 1` confirmed; `amount` is optional (null in many entries); `notes`
  and `tags` optional; `duration` is computed server-side (never send it).
- Timestamps in data are ISO 8601 with numeric offset (server renders local
  `-05:00`); sending UTC `"Z"` values is valid ISO 8601 and Django stores UTC.
- Instance: your own URL over HTTPS (Let's Encrypt works well; self-signed
  fails on device with -1001). The URL lives only in the app's per-device
  settings — the source tree never needs it.
- Phone-side data exports also live in `backups/` (feedings/pumpings JSON) —
  reference material only, do not commit changes to them into the repo.

| Assumption | Used where | Verify |
|---|---|---|
| Feeding `type` choices = ["breast milk", "formula"] | `source/BbMenus.mc` `pushFeedType` | partial: "breast milk" seen in real data; confirm "formula" via OPTIONS |
| Feeding `method` choices = ["bottle", "left breast", "right breast", "both breasts", "parent fed"] | `source/BbMenus.mc` `pushFeedMethod` | same endpooint → actions.POST.method.choices |
| Diaper `wet`/`solid` are required booleans | `BbFlow.postDiaper` | OPTION /api/changes/ |
| Sleep `nap` is a required boolean | sleep flows | OPTION /api/sleep/ |
| Tummy time `milestone` optional (blank ok, omitted OK) | tummy flows | OPTION /api/tummy-times/ |
| Timestamps as UTC ISO 8601 with `Z` parse correctly | `source/BbTime.mc` | one instant-mode test POST, confirm times in web UI |

To fill in: paste the `choices` arrays (or screenshots) here after running the
recon script, and update `source/BbMenus.mc` if anything differs.

### VERIFIED 2026-12-22 (live server, v1.0.3 fix origin)

- **Future-time validation is strict and server-clock-relative.** Both
  `POST /api/feedings/` and `POST /api/changes/` accept UTC `Z` timestamps,
  but Baby Buddy's model `clean()` (`validate_time` in `core/models.py`)
  rejects any timestamp in the future *of the server's clock*:
  - `{"start": ["Date/time can not be in the future."]}` (feeding, on `start`)
  - `{"time": ["Date/time can not be in the future."]}` (diaper change)
  Both return HTTP 400. Timer-based saves are immune (the server fills
  `start`/`end` from the timer and `end` = server `timezone.now()`).
- **Consequence:** every "log now" body stamped with the watch's
  `BbTime.now()` fails whenever the watch clock runs even 1 s ahead of the
  server (app update/reboot before the watch re-syncs time with the phone,
  NTP jitter, manual time set). Since v1.0.3, all quick-log stamps go through
  `BbTime.nowSafe()` — `BbTime.QuickLogLag` (30 s) behind the watch clock —
  making client-timestamped saves immune to watch-ahead skew. Zero-duration
  semantics unchanged (`start == end`).
