# Amber usage request (checked 2026-12-20)

Status: fixed in a54a780, for the release after 1.4.1. Builds up to and including 1.4.1 (22) have the bug. Rick, 2026-12-20: "check the amber usage bug", then "Yes" to making the fix, running the Studio check, and committing and pushing.

Studio check `amberusage` on a54a780, 2026-12-20: all PASS (22 Swift Testing tests, 6 launch tests). None of those tests covers the usage request.

## What the app does

The "Amber Usage (last 7 days)" section on the Prices tab (`AmberUsageCard` in `Powston/Views/Components/AmberViews.swift`) calls `AmberService.fetchUsage` (`Powston/Services/AmberService.swift`). Before the fix, that sent `GET /v1/sites/{id}/usage?startDate=<today-7>&endDate=<today>&resolution=30`. It's the only usage request in the app.

## Finding

The request works, but `resolution=30` drops the first 25 minutes of the first day: nemTime 00:05 to 00:25. That day is the oldest of the 7 shown, so its kWh and cost can be slightly off. The other days are right.

The original suspicion was that Amber rejects the request, because of `resolution` or the date range. It doesn't.

## Evidence

The Home Assistant session ran these read-only on 2026-12-20, on Rick's site (5-minute metering, general and feedIn channels):

| Range | resolution | Result |
|---|---|---|
| 12-13 to 12-20 (the app's request) | 30 | 200, 4022 rows, 12-13 to 12-19, duration 5 |
| 12-13 to 12-20 | none | 200, 4032 rows, same dates, duration 5 |
| 12-14 to 12-20 | 30 | 200, 3446 rows, 12-14 to 12-19 |
| 12-14 to 12-20 | none | 200, 3456 rows, same dates |
| 12-12 to 12-20 | 30 | 422 "Range requested is too large. Maximum 7 days." |
| not recorded | 5 | 400 "Unsupported resolution" |

- The 10 missing rows are five intervals on each of two channels. All the other rows have identical kWh and cost.
- A start and end exactly 7 days apart are accepted.
- Today's usage wasn't in any reply, so the range gives 7 days of data.
- Amber's spec 2.1.0 (`https://app.amber.com.au/swagger.json`) says `resolution` is deprecated and ignored. In practice it isn't fully ignored.

## Fix

Removed `&resolution=30` from the usage request. The 7-day range stays: one day less would show only 6 days. The prices request still sends `resolution=30`; it's a different endpoint and wasn't part of this check.

## Open items

- Ship it in the next version, and check the Amber Usage section on a device.
- Not tested: a site metered in 30-minute intervals.
