//
//  SDXStartedTrial.swift
//  SDXAnalytics
//
//  How a free trial ended. Apple charges, or does not, while the app is closed, so the app stores these two
//  values when a trial starts and asks again at every later look at the subscription.
//

import Foundation

public struct SDXStartedTrial: Sendable, Hashable {

    public enum Outcome: Sendable, Hashable {
        case paid
        case cancelled
    }

    public let productID: String
    public let ends: Date

    public init(productID: String, ends: Date) {
        self.productID = productID
        self.ends = ends
    }

    /// Nil while there is nothing to report yet; then keep the trial and ask again.
    ///
    /// - Parameters:
    ///   - activeProductID: The plan that gives access now; nil for none.
    ///   - isInTrial: Read from the current transaction. StoreKit's renewal info describes the next period.
    ///   - isInBillingRetry: Apple retries a failed first charge for days: neither money nor a cancellation.
    public func outcome(
        activeProductID: String?,
        isInTrial: Bool,
        isInBillingRetry: Bool,
        now: Date = Date()
    ) -> Outcome? {
        guard !isInBillingRetry else { return nil }
        if activeProductID == productID, !isInTrial { return .paid }
        // A day's grace: StoreKit can answer late about a renewal it has just made.
        if activeProductID == nil, now > ends.addingTimeInterval(86_400) { return .cancelled }
        return nil
    }
}
