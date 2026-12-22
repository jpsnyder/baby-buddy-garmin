# AGENTS.md — baby-buddy-garmin

Garmin Connect IQ watch app (Monkey C) that logs to a self-hosted Baby Buddy
server via `Communications.makeWebRequest` (token auth, JSON). Primary device:
Forerunner 255. Store listing + GitHub are both published from this repo.

## Build & verify

```bash
SDK=/var/home/jon/opt/connectiq-sdk-9.3.0/bin
# device build (fr255; also built for fr255m/fr255s/fr255sm/venu441mm/venu445mm)
$SDK/monkeyc -f monkey.jungle -w -o bin/babybuddy-fr255.prg -d fr255 -y devkey/developer_key.der
# store bundle: -e (--package-app) and NO -d bundles all manifest products
$SDK/monkeyc -f monkey.jungle -e -w -o babybuddy.iq -y devkey/developer_key.der
```

- Compile is the only "test"; there is no test suite. Success = `BUILD SUCCESSFUL` / exit 0.
- `Cannot determine if container access...` warnings and the `$BabyBuddyApp`
  glance-process warning are pre-existing noise — don't chase them.
- Missing semicolons in Monkey C are hard compile errors, not style (bit us in
  `BbApi.mc`). Compile before pushing.
- The SDK lives outside PATH (`/var/home/jon/opt/connectiq-sdk-9.3.0`); the
  developer key used by the jungle is `devkey/developer_key.der` (README's
  `.pem` mention is outdated; `gitignore`d).

## CIQ firmware constraints (each caused a real crash — do not "clean up" them away)

From `README.md` (Runtime notes) and enforced throughout `source/`; violating
these is how this app died on device firmware CIQ 5.2.0-era:

- Strings: ONLY `equals`/`length`/half-open `substring`/`toNumber` are verified
  safe. `split`/`find`/`startsWith`/`endsWith` crash or misbehave; `toLower`/
  `toUpper`/contains-style matching are unverified. Timer-name matching is
  explicit-case exact `equals` lines on purpose.
- No `Application.Properties` reads in the glance process (hard VM fault,
  uncatchable). Glance data crosses via `Application.Storage`.
- No `WatchUi` view pushes from `Toybox.Timer` callbacks; `popView` from a
  timer callback *is* safe and drives the 3 s auto-return.
- Menu items need static positional symbols (`:t0…`, `:h0…` in `BbVersion.mc`).
- `WatchUi.switchToView` replaces the top view. The codebase keeps the stack at
  `[main menu -> current]`; preserve that contract in `BbMenus`/`BbFlow`/`BbHistory`.
- DELETE requests must NOT set `:responseType` (empty 204 body → spurious -400).

## Baby Buddy API: verified server behavior

Deep source: `docs/api-notes.md` (verified against the live instance). Highest-value rules:

- **Server rejects any timestamp in the future of ITS clock**: HTTP 400, body
  `{"start": ["Date/time can not be in the future."]}` (feeding `start`, sleep,
  tummy, pumping) or `{"time": [...]}` (diaper). A watch clock ≥1 s ahead of
  the server trips this. That's why every client "now" body must be stamped
  with `BbTime.nowSafe()` (fixed 30 s lag, `BbTime.QuickLogLag`), never
  `BbTime.now()`. Timer-based saves are immune (server fills times itself).
- POST body `{timer: <id>, ...}` overrides `child`/`start`/`end`; the timer is
  stopped and deleted on success (201). Zero-duration quick-logs
  (`start == end`) are valid entries.
- Timestamp wire format: ISO 8601 UTC with `Z` (`BbTime.iso`). `format(FORMAT_SHORT)` on
  `Gregorian.utcInfo()` is required for numeric month/year (FORMAT_MEDIUM
  returns month as a display String). `substring` is half-open [start, end).
- DRF 400 detail extraction lives in `BbFlow.detailText` (what shows on the
  result screen); keep messages one-line readable.

## Repo wiring (non-obvious)

- `BbApi.mc` = request layer; `BbFlow.mc` = build body + POST + result-screen
  callbacks (`SaveCallback` etc.); `BbMenus.mc` = all menu chains incl. timer
  stop-&-save flow; `BbGlance.mc` = glance card fed from `Application.Storage`.
- `manifest.xml` `version` and `BbVersion.mc` `VERSION` must be bumped together
  (splash shows it; store upload uses manifest's).
- Two app listings on the Garmin dashboard: prod `5d1902e3-…` (Approved, this
  is the README store link) and a BETA `d8a6057c-…` (Pending).

## Live server + deploy (careful with real data)

- The `babybuddy-*-settings.json` files at root carry the real server URL and
  token; they're gitignored. STATE-local facts (protected timers, test-entry
  baselines, credential rotation policy) live in `STATE.local.md` (gitignored,
  read it before touching the server).
- Repro'd requests against the live server create REAL baby records. If you
  test POSTs via curl, delete created entries and record the ids back to the
  user (server: see settings file for URL/token).
- Deploy: build `.iq` with `-e`, then Garmin dashboard → Baby Buddy → Manage
  Your App → Upload New Version → attach file, App Version, What's New,
  "Upload and publish". Review is async (was approved within a day).
  The `(Internal: N)` on the store page tracks the LIVE build ordinal, not
  pending submissions. Signed-in browser session persists in the Playwright
  MCP profile; session snapshots of the flow are the `*.yml` dumps (gitignored).
- `resources/settings/properties.xml` defaults for `base_url`/`api_token` MUST
  stay empty in anything pushed/published (`.iq` is publicly decompilable;
  leaked tokens had to be rotated before — see `STATE.local.md`).
