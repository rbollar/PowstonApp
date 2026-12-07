//
//  PushRefreshKeyTests.swift
//  PowstonTests
//
//  When the app re-registers with the push server at launch: only while price alerts are on,
//  once it has both a device token and a site, and again only if either changes.
//

import Testing
@testable import Powston

struct PushRefreshKeyTests {

    @Test func registersWhenAlertsAreOnWithTokenAndSite() {
        #expect(PushNotificationService.refreshKey(alertsEnabled: true, deviceToken: "abc", siteId: 65, lastKey: nil) == "abc|65")
    }

    @Test func sendsNothingWithAlertsOff() {
        #expect(PushNotificationService.refreshKey(alertsEnabled: false, deviceToken: "abc", siteId: 65, lastKey: nil) == nil)
    }

    @Test func waitsForTokenAndSite() {
        #expect(PushNotificationService.refreshKey(alertsEnabled: true, deviceToken: nil, siteId: 65, lastKey: nil) == nil)
        #expect(PushNotificationService.refreshKey(alertsEnabled: true, deviceToken: "", siteId: 65, lastKey: nil) == nil)
        #expect(PushNotificationService.refreshKey(alertsEnabled: true, deviceToken: "abc", siteId: nil, lastKey: nil) == nil)
    }

    @Test func doesNotRepeatForTheSameTokenAndSite() {
        #expect(PushNotificationService.refreshKey(alertsEnabled: true, deviceToken: "abc", siteId: 65, lastKey: "abc|65") == nil)
    }

    @Test func registersAgainWhenTokenOrSiteChanges() {
        #expect(PushNotificationService.refreshKey(alertsEnabled: true, deviceToken: "def", siteId: 65, lastKey: "abc|65") == "def|65")
        #expect(PushNotificationService.refreshKey(alertsEnabled: true, deviceToken: "abc", siteId: 66, lastKey: "abc|65") == "abc|66")
    }
}
