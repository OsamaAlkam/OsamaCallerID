import CallKit
import Foundation

public enum CallerCategory: String, Codable, CaseIterable, Identifiable {
    case personal = "Personal"
    case business = "Business"
    case delivery = "Delivery"
    case spam = "Spam"
    case other = "Other"

    public var id: String { rawValue }
}

public struct CallerEntry: Identifiable, Codable, Equatable {
    public let id: UUID
    /// E.164 digits without a leading '+' (e.g. 962791234567 or 14155552671).
    public var phoneNumber: CXCallDirectoryPhoneNumber
    public var label: String
    public var category: CallerCategory
    public var isBlocked: Bool
    public var createdAt: Date

    public init(
        id: UUID = UUID(),
        phoneNumber: CXCallDirectoryPhoneNumber,
        label: String,
        category: CallerCategory = .personal,
        isBlocked: Bool = false,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.phoneNumber = phoneNumber
        self.label = label
        self.category = category
        self.isBlocked = isBlocked
        self.createdAt = createdAt
    }

    /// Display-friendly formatted phone number with leading '+'.
    public var formattedNumber: String {
        "+\(phoneNumber)"
    }

    /// Label shown on the iOS incoming call screen.
    public var callKitLabel: String {
        if category == .other {
            return label
        }
        return "\(label) (\(category.rawValue))"
    }
}

/// Shared persistence layer backed by an App Group so both the main app and
/// the Call Directory Extension read the same caller list.
public final class CallerStore {
    public static let appGroupID = "group.com.osamaalkam.callerid"
    public static let extensionBundleID = "com.osamaalkam.callerid.CallDirectoryExtension"

    private static let entriesKey = "caller_entries_v1"
    private let defaults: UserDefaults

    public init(suiteName: String = CallerStore.appGroupID) {
        self.defaults = UserDefaults(suiteName: suiteName) ?? .standard
    }

    public func loadEntries() -> [CallerEntry] {
        guard let data = defaults.data(forKey: Self.entriesKey) else {
            return Self.defaultSampleEntries
        }
        do {
            return try JSONDecoder().decode([CallerEntry].self, from: data)
        } catch {
            return []
        }
    }

    public func saveEntries(_ entries: [CallerEntry]) {
        // CallKit requires strictly ascending numeric order with no duplicates.
        var deduplicated: [CXCallDirectoryPhoneNumber: CallerEntry] = [:]
        for entry in entries {
            deduplicated[entry.phoneNumber] = entry
        }
        let sorted = deduplicated.values.sorted { $0.phoneNumber < $1.phoneNumber }
        if let data = try? JSONEncoder().encode(sorted) {
            defaults.set(data, forKey: Self.entriesKey)
        }
    }

    /// Normalizes user-entered phone strings (e.g. "+962 79-123-4567" or "00962791234567")
    /// into a CallKit-compatible E.164 Int64.
    public static func normalizePhoneNumber(_ raw: String) -> CXCallDirectoryPhoneNumber? {
        var digits = raw.filter { $0.isNumber }
        if digits.hasPrefix("00") {
            digits.removeFirst(2)
        }
        guard digits.count >= 7, digits.count <= 15, let number = Int64(digits) else {
            return nil
        }
        return number
    }

    private static let defaultSampleEntries: [CallerEntry] = [
        CallerEntry(
            phoneNumber: 962790000001,
            label: "Aramex Courier",
            category: .delivery
        ),
        CallerEntry(
            phoneNumber: 962650000002,
            label: "Telemarketing",
            category: .spam,
            isBlocked: true
        )
    ]
}
