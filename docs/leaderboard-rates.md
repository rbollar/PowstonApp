# Leaderboard empty: own-site stubs in /api/rates (2026-12-12)

## Status

- Fixed in 29b9dae (Studio check on 497312c, the same code: all PASS, 22 tests, 5 new in
  `PowstonTests/RatesDecodingTests.swift`). Shipped in 1.4.1 (22), which is in TestFlight Internal Testing. Builds up to and including 1.4 (21) have the bug.

## What happened

- A tester (Localvolts, NSW) reported that the leaderboard showed no data. Rick's leaderboard was empty too, for every period
  including 30 days. History was fine, through Thursday 10 Dec on Rick's Amber site.
- Powston changed `GET /api/rates`. Its OpenAPI description now says: *"Regular users get a window around the
  best-ranked of their own sites, with every own site always present in the response - ranked rows are flagged
  is_own_site/eligible, and own sites excluded from this view are appended as eligible=False stubs with an
  ineligible_reason. Staff get the plain board."* It also gained a `cohort` parameter, which the app doesn't use.
- Measured with Rick's key on 2026-12-12, for 2026-11-11..2026-12-11 and for 2026-12-10..2026-12-11 (field names and
  counts only):
  - 52 rows (51 for the short period). All but one have the 18 fields the app reads, plus new ones: `row_num`,
    `total_ranked`, `is_own_site`, `record_count`, `consumption_days` and others.
  - Three of Rick's own sites are ranked with `eligible: true`.
  - The last row is an own site with `eligible: false` and `ineligible_reason: "no_meter_data"`. It has only `site_id`,
    `state`, `row_num`, `is_own_site`, `eligible` and `ineligible_reason`.
- The app decoded the response as `[RatesSiteDTO]`, whose 18 fields are all required. The one stub made the whole
  decode throw. `fetchRatesBatch` and `fetchSingleSite` swallow errors and return nil, so every query came back
  empty, and the card showed nothing without an error. Any user with a site lacking meter data is affected, and
  Localvolts users without a settled feed may be the most likely.

## The fix

- `Powston/Views/Components/LeaderboardCard.swift`:
  - `RatesDecoding.rows(from:)` decodes rows one at a time through `LossyArray`, which skips elements that don't
    decode (stubs, nulls, numbers). It drops rows with `eligible == false`.
  - `RatesSiteDTO` gains an optional `eligible`. `fetchSingleSite` now picks the requested site by id instead of
    taking the first row, since stubs can come back beside it.
- `Powston/Services/PowstonAPI+DayRates.swift` `fetchDailyRates`: the same lossy decode, filtered to the requested
  site. Its only caller, `hasMeterData`, has no callers today.
- Tests cover: a stub after good rows; rows without the new flags (the old response); a complete row marked
  ineligible; null and number elements; and a non-array response (an auth error).

## Recipe: look at the response shape without exposing data

Put the key in a 0600 file (`umask 077; pbpaste > <scratch>/powston_key`). Then, in Python run with `-I`, read it,
call `https://app.powston.com/api/rates?start_date=YYYY-MM-DD&end_date=YYYY-MM-DD&limit=50` with
`Authorization: Bearer <key>` and a browser User-Agent (Cloudflare blocks others with error 1010). Print only
which fields each row has or lacks, and the `eligible`, `is_own_site` and `ineligible_reason` values of own rows.
Delete the key file afterward. Without a key the endpoint returns 401. The spec at
`https://app.powston.com/api/openapi.json` gives the parameters but not the row schema.

## Open

- Rick, 2026-12-13, on 1.4.1 (22) on his iPhone: "Leaderboard is working." Open: external testing and an App Store 1.4.1. 1.4 (21) is released, so App Store Connect won't take new 1.4 builds.
- The app doesn't use the new `cohort` ("sites like yours") option or `total_ranked`. Both may be worth using
  later.
- Errors from the leaderboard fetch are still silent. A visible "couldn't load" state would have made this obvious.
