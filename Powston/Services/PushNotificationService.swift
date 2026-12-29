//
//  PushNotificationService.swift
//  Powston
//
//  Handles registration with push notification server
//

import Foundation

class PushNotificationService {
    static let shared = PushNotificationService()
    
    // MARK: - Configuration
    
    private let serverURL = "https://push.bollar.com"
    /// The push server's app secret. It isn't in the repo: the ship script writes it into
    /// the build's Info.plist (PowstonPushSecret) from a root-only file on the build box.
    /// Without it, as in local builds, the app doesn't register for price alerts.
    private let sharedSecret = Bundle.main.object(forInfoDictionaryKey: "PowstonPushSecret") as? String ?? ""
    
    private var apnsEnvironment: String {
        #if DEBUG
        return "sandbox"
        #else
        return "production"
        #endif
    }
    
    // MARK: - Registration
    
    /// Register device for push notifications
    func register(
        deviceToken: String,
        state: String,
        network: String,
        tariff: String,
        exportTariff: String,
        marketCosts: Double?,
        sellAbove: Double?,
        sellBelow: Double?,
        buyAbove: Double?,
        buyBelow: Double?,
        spikeThreshold: Double?
    ) async -> Bool {
        guard !sharedSecret.isEmpty else {
            print("⚠️ Push registration: no push secret in this build")
            return false
        }
        guard let url = URL(string: "\(serverURL)/api/push/register") else {
            print("❌ Push registration: Invalid URL")
            return false
        }
        
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(sharedSecret, forHTTPHeaderField: "X-Push-Secret")
        
        let payload: [String: Any] = [
            "device_token": deviceToken,
            "state": state,
            "network": network,
            "tariff": tariff,
            "export_tariff": exportTariff,
            "market_costs": marketCosts ?? 2,
            "apns_environment": apnsEnvironment,
            "thresholds": [
                "sell_above": sellAbove as Any,
                "sell_below": sellBelow as Any,
                "buy_above": buyAbove as Any,
                "buy_below": buyBelow as Any,
                "spike_threshold": spikeThreshold as Any,
            ]
        ]
        
        do {
            request.httpBody = try JSONSerialization.data(withJSONObject: payload)
            
            let (data, response) = try await URLSession.shared.data(for: request)
            
            guard let httpResponse = response as? HTTPURLResponse else {
                print("❌ Push registration: Invalid response")
                return false
            }
            
            if httpResponse.statusCode == 200 {
                if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                   let action = json["action"] as? String {
                    print("✅ Push registration (\(apnsEnvironment)): \(action)")
                }
                return true
            } else {
                let body = String(data: data, encoding: .utf8) ?? "no body"
                print("❌ Push registration failed: \(httpResponse.statusCode) - \(body)")
                return false
            }
        } catch {
            print("❌ Push registration error: \(error)")
            return false
        }
    }
    
    /// Unregister device from push notifications
    func unregister(deviceToken: String) async -> Bool {
        guard !sharedSecret.isEmpty else { return false }
        guard let url = URL(string: "\(serverURL)/api/push/register") else {
            print("❌ Push unregister: Invalid URL")
            return false
        }
        
        var request = URLRequest(url: url)
        request.httpMethod = "DELETE"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(sharedSecret, forHTTPHeaderField: "X-Push-Secret")
        
        let payload: [String: Any] = [
            "device_token": deviceToken
        ]
        
        do {
            request.httpBody = try JSONSerialization.data(withJSONObject: payload)
            
            let (data, response) = try await URLSession.shared.data(for: request)
            
            guard let httpResponse = response as? HTTPURLResponse else {
                print("❌ Push unregister: Invalid response")
                return false
            }
            
            if httpResponse.statusCode == 200 {
                print("✅ Push unregistered")
                return true
            } else {
                let body = String(data: data, encoding: .utf8) ?? "no body"
                print("❌ Push unregister failed: \(httpResponse.statusCode) - \(body)")
                return false
            }
        } catch {
            print("❌ Push unregister error: \(error)")
            return false
        }
    }
    
    // MARK: - Launch re-registration

    /// The token and site last registered this launch, so a data refresh doesn't register again.
    private var lastRefreshKey: String?

    /// Re-registers with the push server while price alerts are on: once per launch, and again
    /// when the APNs token or the selected site changes. The server's subscriber list then
    /// fills back in as people open the app, so losing it doesn't silently stop alerts.
    /// With alerts off it sends nothing (turning them off already unregisters).
    func refreshRegistrationIfNeeded(api: PowstonAPI) async {
        guard let key = Self.refreshKey(
            alertsEnabled: UserDefaults.standard.bool(forKey: "price_alerts_enabled"),
            deviceToken: NotificationManager.shared.getDeviceToken(),
            siteId: api.selectedSite?.id,
            lastKey: lastRefreshKey
        ) else { return }
        lastRefreshKey = key
        if await !registerWithCurrentSettings(api: api) {
            lastRefreshKey = nil  // try again on the next trigger
        }
    }

    /// The key to register under, or nil when there's nothing to do: alerts off, no token or
    /// site yet, or this token and site already registered this launch.
    nonisolated static func refreshKey(alertsEnabled: Bool, deviceToken: String?, siteId: Int?, lastKey: String?) -> String? {
        guard alertsEnabled, let deviceToken, !deviceToken.isEmpty, let siteId else { return nil }
        let key = "\(deviceToken)|\(siteId)"
        return key == lastKey ? nil : key
    }

    /// Convenience method using current settings
    func registerWithCurrentSettings(api: PowstonAPI) async -> Bool {
        guard let token = NotificationManager.shared.getDeviceToken() else {
            print("❌ Push registration: No device token")
            return false
        }
        
        guard let site = api.selectedSite else {
            print("❌ Push registration: No site selected")
            return false
        }
        
        // Need state, network, and tariff
        guard let state = site.state, !state.isEmpty,
              let network = site.network, !network.isEmpty,
              let tariff = site.tariff, !tariff.isEmpty else {
            print("❌ Push registration: Missing site info (state/network/tariff)")
            return false
        }
        
        // Export tariff - same as tariff in QLD, may differ elsewhere
        let exportTariff = site.exportTariff ?? tariff
        
        // Market costs - null means 2 (standard), higher for Amber
        let marketCosts = site.marketCosts
        
        // Get thresholds from UserDefaults
        let priceAlertsEnabled = UserDefaults.standard.bool(forKey: "price_alerts_enabled")
        guard priceAlertsEnabled else {
            return await unregister(deviceToken: token)
        }
        
        let sellAbove: Double? = UserDefaults.standard.bool(forKey: "sell_above_enabled")
            ? PriceAlertThreshold.sellAbove.cents() : nil
        let sellBelow: Double? = UserDefaults.standard.bool(forKey: "sell_below_enabled")
            ? PriceAlertThreshold.sellBelow.cents() : nil
        let buyAbove: Double? = UserDefaults.standard.bool(forKey: "buy_above_enabled")
            ? PriceAlertThreshold.buyAbove.cents() : nil
        let buyBelow: Double? = UserDefaults.standard.bool(forKey: "buy_below_enabled")
            ? PriceAlertThreshold.buyBelow.cents() : nil
        let spikeThreshold: Double? = UserDefaults.standard.bool(forKey: "spike_alerts_enabled")
            ? PriceAlertThreshold.spike.cents() * 10  // ¢/kWh → $/MWh
            : nil
        
        let hasAnyThreshold = sellAbove != nil || sellBelow != nil || buyAbove != nil || buyBelow != nil || spikeThreshold != nil
        guard hasAnyThreshold else {
            return await unregister(deviceToken: token)
        }
        
        return await register(
            deviceToken: token,
            state: state,
            network: network,
            tariff: tariff,
            exportTariff: exportTariff,
            marketCosts: marketCosts,
            sellAbove: sellAbove,
            sellBelow: sellBelow,
            buyAbove: buyAbove,
            buyBelow: buyBelow,
            spikeThreshold: spikeThreshold
        )
    }
}

/// The price alert thresholds, in ¢/kWh, and the value each slider shows before it's moved.
/// `@AppStorage` doesn't save its default, and `UserDefaults.double(forKey:)` reads a missing value
/// as 0, so an alert turned on without moving its slider used to be sent as 0¢.
/// A saved 0 is kept: it's a valid choice on every slider except the spike one.
nonisolated enum PriceAlertThreshold: String, CaseIterable {
    case sellAbove = "sell_above_threshold"
    case sellBelow = "sell_below_threshold"
    case buyAbove = "buy_above_threshold"
    case buyBelow = "buy_below_threshold"
    case spike = "spike_threshold"

    var defaultCents: Double {
        switch self {
        case .sellAbove: 40
        case .sellBelow: 20
        case .buyAbove: 40
        case .buyBelow: 15
        case .spike: 50
        }
    }

    /// The saved threshold, or the one the slider shows if it was never moved.
    func cents(in defaults: UserDefaults = .standard) -> Double {
        defaults.object(forKey: rawValue) as? Double ?? defaultCents
    }
}

extension Notification.Name {
    /// Posted after APNs gives the app a device token (stored as "apns_device_token").
    static let apnsDeviceTokenDidUpdate = Notification.Name("apnsDeviceTokenDidUpdate")
}
