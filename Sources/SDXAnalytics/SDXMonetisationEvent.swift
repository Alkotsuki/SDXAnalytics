//
//  SDXMonetisationEvent.swift
//  SDXAnalytics
//
//  What every app reports about money, under one name and with one set of parameters.
//
//  The one vocabulary this package does know. Two apps that each kept their own copy ended up with
//  different names for one step and different revenue for one sale; here neither can happen. What a
//  purchase *is* (which product, which device, whether it was a trial) stays the app's to decide.
//

import Foundation

public enum SDXMonetisationEvent: Sendable, Hashable {

    case paywallShown(trigger: String)
    case paywallDismissed(trigger: String)
    case packSheetShown(trigger: String)
    case planSelected(productID: String)
    case purchaseInitiated(productID: String)
    /// Ask to Buy or a bank's check. Not a failure.
    case purchasePending(productID: String)
    case purchaseFailed(productID: String, reason: String)
    /// Recorded through `SDXSale.events`, which adds what belongs beside it.
    case purchaseCompleted(SDXSale)
    /// A plan started, as a trial or paid: the one event to optimise ads for. No price, and a trial that
    /// turns paid does not repeat it. Leave it out of `conversionEvents`: Meta takes it as a custom event.
    case subscriptionStarted(productID: String)
    case trialStarted(productID: String, currency: String?)
    /// Apple has charged for a trial that started on this device.
    case trialConverted(productID: String, price: Decimal, currency: String?)
    case trialCancelled(productID: String)
    case refundDetected(productID: String)
    case restoreRequested(screen: String)
    case restoreCompleted(restoredCount: Int)
    case restoreFailed(reason: String)

    public var name: String {
        switch self {
        case .paywallShown: "paywall_shown"
        case .paywallDismissed: "paywall_dismissed"
        case .packSheetShown: "pack_sheet_shown"
        case .planSelected: "plan_selected"
        case .purchaseInitiated: "purchase_initiated"
        case .purchasePending: "purchase_pending"
        case .purchaseFailed: "purchase_failed"
        case .purchaseCompleted: "purchase_completed"
        case .subscriptionStarted: "subscription_started"
        case .trialStarted: "trial_started"
        case .trialConverted: "trial_converted"
        case .trialCancelled: "trial_cancelled"
        case .refundDetected: "refund_detected"
        case .restoreRequested: "restore_requested"
        case .restoreCompleted: "restore_completed"
        case .restoreFailed: "restore_failed"
        }
    }

    public var parameters: [String: SDXAnalyticsValue] {
        switch self {
        case .paywallShown(let trigger), .paywallDismissed(let trigger), .packSheetShown(let trigger):
            return ["trigger": .string(trigger)]
        case .planSelected(let id), .purchaseInitiated(let id), .purchasePending(let id),
             .subscriptionStarted(let id), .trialCancelled(let id), .refundDetected(let id):
            return ["product_id": .string(id)]
        case .purchaseFailed(let id, let reason):
            return ["product_id": .string(id), "reason": .string(reason)]
        case .purchaseCompleted(let sale):
            var parameters: [String: SDXAnalyticsValue] = [
                "product_id": .string(sale.productID),
                "price": .string("\(sale.price)"),
                "currency": .string(sale.currency ?? Self.unknown),
                "storefront": .string(sale.storefront ?? Self.unknown),
            ]
            if let id = sale.transactionID { parameters["transaction_id"] = .string(id) }
            return parameters
        case .trialStarted(let id, let currency):
            // Meta's SDK logs a Start Trial of its own. It drops one of the two only when the value, the
            // currency and `fb_content_id` agree; without all three the trial is counted twice.
            return [
                "product_id": .string(id), "fb_content_id": .string(id),
                "currency": .string(currency ?? Self.unknown), "value": 0,
            ]
        case .trialConverted(let id, let price, let currency):
            return ["product_id": .string(id), "price": .string("\(price)"), "currency": .string(currency ?? Self.unknown)]
        case .restoreRequested(let screen):
            return ["screen": .string(screen)]
        case .restoreCompleted(let count):
            return ["restored_count": .string("\(count)")]
        case .restoreFailed(let reason):
            return ["reason": .string(reason)]
        }
    }

    /// What to hand to `SDXAnalyticsClient.purchase` beside the event. Nil when no money moved, and when the
    /// currency is unknown: every vendor rejects or mis-sums an amount without one.
    public var revenue: SDXAnalyticsPurchase? {
        switch self {
        case .purchaseCompleted(let sale):
            guard sale.price != .zero, let currency = sale.currency else { return nil }
            return SDXAnalyticsPurchase(
                productID: sale.productID, price: sale.price, currencyCode: currency,
                transactionID: sale.transactionID, revenueType: sale.kind == .pack ? "pack" : "subscription"
            )
        case .trialConverted(let id, let price, let currency?) where price != .zero:
            return SDXAnalyticsPurchase(productID: id, price: price, currencyCode: currency, revenueType: "subscription")
        default:
            return nil
        }
    }

    private static let unknown = "unknown"
}

extension SDXMonetisationEvent: SDXAnalyticsEventConvertible {
    public var analyticsEvent: SDXAnalyticsEvent { SDXAnalyticsEvent(name: name, parameters: parameters) }
}

/// One purchase made on this device. Never build one for a restore, a renewal, a replay or another
/// device's purchase: nothing downstream could tell it from a new sale.
public struct SDXSale: Sendable, Hashable {

    public enum Kind: Sendable, Hashable {
        /// A free trial.
        case trial
        /// A subscription paid from the first day, an introductory price included.
        case plan
        case pack
    }

    public let kind: Kind
    public let productID: String
    /// What was charged: always zero for a trial.
    public let price: Decimal
    public let currency: String?
    public let storefront: String?
    /// Leave nil to keep it on the device.
    public let transactionID: String?

    public init(
        kind: Kind,
        productID: String,
        price: Decimal,
        currency: String?,
        storefront: String?,
        transactionID: String? = nil
    ) {
        self.kind = kind
        self.productID = productID
        self.price = kind == .trial ? .zero : price
        self.currency = currency
        self.storefront = storefront
        self.transactionID = transactionID
    }

    /// Everything one sale reports, in order.
    public var events: [SDXMonetisationEvent] {
        switch kind {
        case .pack:
            [.purchaseCompleted(self)]
        case .plan:
            [.purchaseCompleted(self), .subscriptionStarted(productID: productID)]
        case .trial:
            [.purchaseCompleted(self), .subscriptionStarted(productID: productID),
             .trialStarted(productID: productID, currency: currency)]
        }
    }
}
