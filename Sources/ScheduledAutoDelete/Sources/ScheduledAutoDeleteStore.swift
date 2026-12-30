import Foundation

/// Persisted auto-delete rule attached to a single scheduled (or newly published) post.
///
/// NOTE: Telegram's official MTProto server currently lacks a per-message TTL paired with
/// `schedule_date`. This store holds the rule on-device so the entire UX flow works offline
/// and can be swapped for server-synced fields once supported (see README "Server API").
public struct ScheduledAutoDeleteRecord: Codable, Equatable {
    public let peerId: Int64
    public let messageId: Int32
    /// Unix timestamp when the post is scheduled to publish.
    public let publishTimestamp: Int32
    /// Seconds after `publishTimestamp` when the post should self-destruct.
    public let autoDeletePeriod: Int32

    public var expirationTimestamp: Int32 {
        return self.publishTimestamp.addingReportingOverflow(self.autoDeletePeriod).partialValue
    }

    public init(
        peerId: Int64,
        messageId: Int32,
        publishTimestamp: Int32,
        autoDeletePeriod: Int32
    ) {
        self.peerId = peerId
        self.messageId = messageId
        self.publishTimestamp = publishTimestamp
        self.autoDeletePeriod = ScheduledAutoDeleteConfig.normalizedDuration(autoDeletePeriod)
            ?? ScheduledAutoDeleteConfig.minDurationSeconds
    }

    public func remainingSeconds(at now: TimeInterval) -> TimeInterval {
        return max(0.0, Double(self.expirationTimestamp) - now)
    }

    public func isExpired(at now: TimeInterval) -> Bool {
        return now >= Double(self.expirationTimestamp)
    }
}

/// Abstract key-value persistence backend so tests can run cleanly in memory.
public protocol ScheduledAutoDeleteKeyValueStore: AnyObject {
    func data(forKey key: String) -> Data?
    func set(_ data: Data?, forKey key: String)
}

extension UserDefaults: ScheduledAutoDeleteKeyValueStore {
    public func set(_ data: Data?, forKey key: String) {
        if let data {
            self.set(data as Any, forKey: key)
        } else {
            self.removeObject(forKey: key)
        }
    }
}

/// Manages per-post auto-delete schedules and exposes due-for-deletion records.
public final class ScheduledAutoDeleteStore {
    public static let defaultStorageKey = "org.telegram.scheduledAutoDelete.records.v1"
    public static let shared = ScheduledAutoDeleteStore()

    private let backingStore: ScheduledAutoDeleteKeyValueStore
    private let storageKey: String
    private let nowProvider: () -> TimeInterval
    private let lock = NSLock()
    private var records: [String: ScheduledAutoDeleteRecord] = [:]

    public init(
        backingStore: ScheduledAutoDeleteKeyValueStore = UserDefaults.standard,
        storageKey: String = ScheduledAutoDeleteStore.defaultStorageKey,
        nowProvider: @escaping () -> TimeInterval = { Date().timeIntervalSince1970 }
    ) {
        self.backingStore = backingStore
        self.storageKey = storageKey
        self.nowProvider = nowProvider
        self.loadLocked()
    }

    public func setRule(
        peerId: Int64,
        messageId: Int32,
        publishTimestamp: Int32,
        autoDeletePeriod: Int32?
    ) {
        self.lock.lock()
        defer { self.lock.unlock() }

        let key = Self.key(peerId: peerId, messageId: messageId)
        guard let normalized = ScheduledAutoDeleteConfig.normalizedDuration(autoDeletePeriod) else {
            self.records.removeValue(forKey: key)
            self.saveLocked()
            return
        }

        self.records[key] = ScheduledAutoDeleteRecord(
            peerId: peerId,
            messageId: messageId,
            publishTimestamp: publishTimestamp,
            autoDeletePeriod: normalized
        )
        self.saveLocked()
    }

    public func rule(peerId: Int64, messageId: Int32) -> ScheduledAutoDeleteRecord? {
        self.lock.lock()
        defer { self.lock.unlock() }
        return self.records[Self.key(peerId: peerId, messageId: messageId)]
    }

    public func rules(forPeerId peerId: Int64) -> [ScheduledAutoDeleteRecord] {
        self.lock.lock()
        defer { self.lock.unlock() }
        return self.records.values
            .filter { $0.peerId == peerId }
            .sorted { $0.expirationTimestamp < $1.expirationTimestamp }
    }

    public func removeRule(peerId: Int64, messageId: Int32) {
        self.lock.lock()
        defer { self.lock.unlock() }
        if self.records.removeValue(forKey: Self.key(peerId: peerId, messageId: messageId)) != nil {
            self.saveLocked()
        }
    }

    /// Returns all records whose expiration timestamp has passed at the current clock time.
    public func expiredRecords() -> [ScheduledAutoDeleteRecord] {
        let now = self.nowProvider()
        self.lock.lock()
        defer { self.lock.unlock() }
        return self.records.values
            .filter { $0.isExpired(at: now) }
            .sorted { $0.expirationTimestamp < $1.expirationTimestamp }
    }

    /// Removes and returns all expired records so the caller can delete the messages
    /// using Telegram's standard deletion path.
    @discardableResult
    public func consumeExpiredRecords() -> [ScheduledAutoDeleteRecord] {
        let expired = self.expiredRecords()
        guard !expired.isEmpty else {
            return []
        }
        self.lock.lock()
        defer { self.lock.unlock() }
        for record in expired {
            self.records.removeValue(forKey: Self.key(peerId: record.peerId, messageId: record.messageId))
        }
        self.saveLocked()
        return expired
    }

    /// Clears all persisted rules (useful for demo reset).
    public func removeAll() {
        self.lock.lock()
        defer { self.lock.unlock() }
        self.records.removeAll()
        self.saveLocked()
    }

    private static func key(peerId: Int64, messageId: Int32) -> String {
        return "\(peerId):\(messageId)"
    }

    private func loadLocked() {
        guard let data = self.backingStore.data(forKey: self.storageKey) else {
            return
        }
        if let decoded = try? JSONDecoder().decode([String: ScheduledAutoDeleteRecord].self, from: data) {
            self.records = decoded
        }
    }

    private func saveLocked() {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let data = try? encoder.encode(self.records)
        self.backingStore.set(data, forKey: self.storageKey)
    }
}
