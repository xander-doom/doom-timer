import Foundation
import StoreKit

/// The Ko-fi tip link in Settings. External payment links are only allowed on the US App Store
/// (App Review Guideline 3.1.1(a)), so it's shown only when the user's App Store storefront is the US.
enum SupportLink {
    static let url = URL(string: "https://ko-fi.com/xanderdoom")!

    private static var cached: Bool?

    static func isAvailable() async -> Bool {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-supportlink") { return true }
        #endif
        if let cached { return cached }
        let us = await Storefront.current?.countryCode == "USA"
        cached = us
        return us
    }
}
