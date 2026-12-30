//
//  WatchKeyRemovalTests.swift
//  PowstonTests
//
//  The watch signs out only when the user removed the key, never because a key is missing.
//

import Foundation
import Testing
@testable import Powston

struct WatchKeyRemovalTests {
    private func removed(key: String = "", demo: Bool = false, removed: Bool) -> Bool {
        WatchCredentialMessage.context(apiKey: key, baseURL: "https://app.powston.com", siteId: 1, demoMode: demo, keyRemoved: removed)["api_key_removed"] != nil
    }

    @Test func onlyADeliberateRemovalSaysSo() {
        #expect(removed(removed: true))
        #expect(!removed(removed: false))              // a new install
        #expect(!removed(key: "new key", removed: true))
        #expect(!removed(demo: true, removed: true))   // sent again when demo mode ends
    }
}
