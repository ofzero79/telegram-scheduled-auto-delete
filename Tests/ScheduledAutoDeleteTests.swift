import XCTest
@testable import ScheduledAutoDelete

private final class InMemoryKeyValueStore: ScheduledAutoDeleteKeyValueStore {
    private var storage: [String: Data] = [:]

    func data(forKey key: String) -> Data? {
        return self.storage[key]
    }

    func set(_ data: Data?, forKey key: String) {
        if let data {
            self.storage[key] = data
        } else {
            self.storage.removeValue(forKey: key)
        }
    }
}

final class ScheduledAutoDeleteTests: XCTestCase {
    func testPresetsMatchExpectedSeconds() {
        XCTAssertEqual(ScheduledAutoDeleteConfig.presets, [3_600, 21_600, 43_200, 86_400])
    }

    func testNormalizedDurationClampsAndHandlesOff() {
        XCTAssertNil(ScheduledAutoDeleteConfig.normalizedDuration(nil))
        XCTAssertNil(ScheduledAutoDeleteConfig.normalizedDuration(0))
        XCTAssertNil(ScheduledAutoDeleteConfig.normalizedDuration(-10))
        XCTAssertEqual(ScheduledAutoDeleteConfig.normalizedDuration(10), 60)
        XCTAssertEqual(ScheduledAutoDeleteConfig.normalizedDuration(21_600), 21_600)
        XCTAssertEqual(ScheduledAutoDeleteConfig.normalizedDuration(999 * 86_400), 30 * 86_400)
    }

    func testCustomDurationAndComponentRoundTrip() {
        let duration = ScheduledAutoDeleteConfig.customDuration(days: 2, hours: 6, minutes: 15)
        let parts = ScheduledAutoDeleteConfig.components(from: duration)
        XCTAssertEqual(parts.days, 2)
        XCTAssertEqual(parts.hours, 6)
        XCTAssertEqual(parts.minutes, 15)

        // Zero clamps to 1 minute minimum.
        XCTAssertEqual(ScheduledAutoDeleteConfig.customDuration(days: 0, hours: 0, minutes: 0), 60)
        // >30 days clamps to 30 days.
        XCTAssertEqual(ScheduledAutoDeleteConfig.customDuration(days: 45, hours: 12, minutes: 0), 30 * 86_400)
    }

    func testDisplayLabelsAndCountdownFormatting() {
        XCTAssertEqual(ScheduledAutoDeleteConfig.displayLabel(for: nil), "Off")
        XCTAssertEqual(ScheduledAutoDeleteConfig.displayLabel(for: 3_600), "1 hour")
        XCTAssertEqual(ScheduledAutoDeleteConfig.displayLabel(for: 21_600), "6 hours")
        XCTAssertEqual(ScheduledAutoDeleteConfig.displayLabel(for: 43_200), "12 hours")
        XCTAssertEqual(ScheduledAutoDeleteConfig.displayLabel(for: 86_400), "1 day")
        XCTAssertEqual(ScheduledAutoDeleteConfig.displayLabel(for: 1_800), "30 mins")

        XCTAssertEqual(ScheduledAutoDeleteConfig.formatCountdown(21_600), "6:00:00")
        XCTAssertEqual(ScheduledAutoDeleteConfig.formatCountdown(3_665), "1:01:05")
        XCTAssertEqual(ScheduledAutoDeleteConfig.formatCountdown(90_061), "1d 01:01:01")
        XCTAssertEqual(ScheduledAutoDeleteConfig.formatCountdown(-5), "0:00:00")
    }

    func testPhaseTransitionsForSixHourPost() {
        let total: Int32 = 21_600
        XCTAssertEqual(ScheduledAutoDeleteConfig.phase(remainingSeconds: 21_600, totalSeconds: total), .normal)
        XCTAssertEqual(ScheduledAutoDeleteConfig.phase(remainingSeconds: 7_201, totalSeconds: total), .normal)
        XCTAssertEqual(ScheduledAutoDeleteConfig.phase(remainingSeconds: 7_200, totalSeconds: total), .warning)
        XCTAssertEqual(ScheduledAutoDeleteConfig.phase(remainingSeconds: 1_800, totalSeconds: total), .urgent)
        XCTAssertEqual(ScheduledAutoDeleteConfig.phase(remainingSeconds: 0, totalSeconds: total), .expired)
    }

    func testStorePersistenceAndExpirationConsumption() {
        let backing = InMemoryKeyValueStore()
        var now: TimeInterval = 1_000_000
        let store = ScheduledAutoDeleteStore(backingStore: backing, nowProvider: { now })

        store.setRule(peerId: -1001, messageId: 42, publishTimestamp: 1_000_000, autoDeletePeriod: 21_600)
        XCTAssertNotNil(store.rule(peerId: -1001, messageId: 42))
        XCTAssertTrue(store.expiredRecords().isEmpty)

        // Reload from same backing store to verify JSON persistence.
        let reloaded = ScheduledAutoDeleteStore(backingStore: backing, nowProvider: { now })
        XCTAssertEqual(reloaded.rule(peerId: -1001, messageId: 42)?.expirationTimestamp, 1_021_600)

        // Advance past expiration and consume once.
        now = 1_021_600
        let expired = reloaded.consumeExpiredRecords()
        XCTAssertEqual(expired.count, 1)
        XCTAssertEqual(expired.first?.messageId, 42)
        XCTAssertNil(reloaded.rule(peerId: -1001, messageId: 42))
    }

    func testSettingOffRemovesExistingRule() {
        let backing = InMemoryKeyValueStore()
        let store = ScheduledAutoDeleteStore(backingStore: backing, nowProvider: { 0 })
        store.setRule(peerId: -1001, messageId: 7, publishTimestamp: 100, autoDeletePeriod: 3_600)
        XCTAssertNotNil(store.rule(peerId: -1001, messageId: 7))

        store.setRule(peerId: -1001, messageId: 7, publishTimestamp: 100, autoDeletePeriod: nil)
        XCTAssertNil(store.rule(peerId: -1001, messageId: 7))
    }
}
