# Price alerts turned on without moving the slider (2026-12-29)

Status: fixed on `main` for the next version. Not released.

## What was wrong
- Each alert's settings row shows a starting value (`@AppStorage` default) that is never saved. Push registration read the setting with `UserDefaults.double(forKey:)`, which returns 0 when nothing is saved. So an alert turned on without moving its slider was registered as 0¢.
- Effect, by alert: "above" alerts at 0¢ fire all the time; "below" alerts at 0¢ almost never fire, so people miss them.
- The alerts the app raises itself (`checkPriceAlert`) skipped a threshold of 0, so an untouched slider raised none.
- The banner's starting value for Sell Below was 5¢, while the settings screen showed 20¢.

## Evidence (push server, 2026-12-29, 32 devices)
- Low buy alerts: 6 of 16 saved as 0. High sell (20 devices), low sell (2) and high buy (2): none.
- Spike alerts: 2 devices had 0 on 2026-12-28. The server now treats a spike threshold of 0 as 50¢, because that slider starts at 20¢.
- The server can't do the same for the others: their sliders run from -10¢ to 100¢, so 0 can be a choice.

## The fix
- `PriceAlertThreshold` in `Powston/Services/PushNotificationService.swift` holds the five setting names and starting values (40, 20, 40, 15 and 50¢). The settings screen, banner, push registration and `checkPriceAlert` all use it.
- An unset threshold now means the number on the screen. A saved 0 stays 0.
- The app registers again at each launch, so affected devices correct themselves when the updated app first opens.
- Tests: `PowstonTests/PriceAlertThresholdTests.swift`.
- Studio check of bed3c20, 2026-12-29: all PASS (iOS, watch, tvOS builds, 25 unit tests, 6 UI tests, watch launch). Not tried on a real phone against the push server.

## Decisions
- Rick, 2026-12-29: "yes" to writing it, testing it on the Studio and committing it for the next version, without pushing or releasing.

## Left as it was
- `PriceForecastService.userSpikeThreshold` reads Sell Above and treats 0 as "not set" on purpose.
- `checkPriceAlert` still skips thresholds of 0¢ or less, so someone who chose one gets the push notification but not the alert raised inside the app.
