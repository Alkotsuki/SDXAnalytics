//
//  MonetisationEventTests.swift
//  SDXAnalyticsTests
//
//  What each sale reports, and what counts as money: the rules both apps rely on.
//

import Foundation
import Testing
@testable import SDXAnalytics

struct MonetisationEventTests {

    private func sale(_ kind: SDXSale.Kind, currency: String? = "USD") -> SDXSale {
        SDXSale(kind: kind, productID: "p", price: 24.99, currency: currency, storefront: "USA")
    }

    private func revenue(_ sale: SDXSale) -> [Decimal] { sale.events.compactMap(\.revenue?.price) }

    @Test func aTrialStartsASubscriptionAndBringsNoMoney() {
        #expect(sale(.trial).events.map(\.name) == ["purchase_completed", "subscription_started", "trial_started"])
        #expect(sale(.trial).price == .zero)
        #expect(revenue(sale(.trial)).isEmpty)
    }

    @Test func aPaidPlanStartsASubscriptionAndIsOneSale() {
        #expect(sale(.plan).events.map(\.name) == ["purchase_completed", "subscription_started"])
        #expect(revenue(sale(.plan)) == [24.99])
        #expect(sale(.plan).events[0].revenue?.revenueType == "subscription")
    }

    @Test func aPackIsOneSaleAndNoSubscription() {
        #expect(sale(.pack).events.map(\.name) == ["purchase_completed"])
        #expect(revenue(sale(.pack)) == [24.99])
        #expect(sale(.pack).events[0].revenue?.revenueType == "pack")
    }

    @Test func aConvertedTrialIsMoneyAndNoSecondStart() {
        let event = SDXMonetisationEvent.trialConverted(productID: "p", price: 24.99, currency: "USD")
        #expect(event.name == "trial_converted")
        #expect(event.revenue?.price == 24.99 && event.revenue?.revenueType == "subscription")
    }

    @Test func withoutACurrencyTheEventStaysAndTheMoneyGoes() {
        #expect(revenue(sale(.plan, currency: nil)).isEmpty)
        #expect(sale(.plan, currency: nil).events[0].parameters["currency"] == "unknown")
        #expect(SDXMonetisationEvent.trialConverted(productID: "p", price: 1, currency: nil).revenue == nil)
    }

    @Test func theTransactionTravelsOnlyWhenGiven() {
        #expect(sale(.pack).events[0].parameters["transaction_id"] == nil)
        let named = SDXSale(kind: .pack, productID: "p", price: 1, currency: "USD", storefront: nil, transactionID: "1")
        #expect(named.events[0].parameters["transaction_id"] == "1")
        #expect(named.events[0].revenue?.transactionID == "1")
    }

    /// What Meta's SDK pairs its own Start Trial with ours by.
    @Test func aTrialCarriesWhatMetaPairsItBy() {
        let parameters = SDXMonetisationEvent.trialStarted(productID: "p", currency: "EUR").parameters
        #expect(parameters["value"] == .int(0))
        #expect(parameters["fb_content_id"] == "p")
        #expect(parameters["currency"] == "EUR")
    }

    @Test func aTrialEndsOnce() {
        let ends = Date(timeIntervalSince1970: 1_000_000)
        let trial = SDXStartedTrial(productID: "p", ends: ends)
        func outcome(_ active: String?, inTrial: Bool = false, retry: Bool = false, after seconds: TimeInterval) -> SDXStartedTrial.Outcome? {
            trial.outcome(activeProductID: active, isInTrial: inTrial, isInBillingRetry: retry, now: ends + seconds)
        }
        #expect(outcome("p", inTrial: true, after: -60) == nil)
        #expect(outcome(nil, after: -60) == nil) // StoreKit did not answer while it was running
        #expect(outcome(nil, after: 3_600) == nil)
        #expect(outcome(nil, after: 90_000) == .cancelled)
        #expect(outcome("p", after: 60) == .paid)
        #expect(outcome("p", retry: true, after: 60) == nil)
        #expect(outcome("other", after: 90_000) == nil)
    }
}
