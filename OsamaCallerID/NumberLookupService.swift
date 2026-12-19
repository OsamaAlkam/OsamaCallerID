import CallKit
import Contacts
import Foundation

struct LookupResult: Equatable {
    let normalizedNumber: CXCallDirectoryPhoneNumber
    let formattedNumber: String
    let name: String?
    let source: String
    let category: CallerCategory?
    let carrierOrRegion: String?
    let isBlocked: Bool
}

struct OnlineLookupConfig: Codable, Equatable {
    /// Endpoint URL with `{number}` placeholder (e.g. `https://truecaller4.p.rapidapi.com/api/v1/getDetails?phone={number}&countryCode=JO`)
    var endpointURL: String
    var apiKey: String
    var rapidAPIHost: String

    static let storageKey = "online_lookup_config_v1"

    static func load() -> OnlineLookupConfig {
        guard let data = UserDefaults.standard.data(forKey: storageKey),
              let config = try? JSONDecoder().decode(OnlineLookupConfig.self, from: data) else {
            return OnlineLookupConfig(endpointURL: "", apiKey: "", rapidAPIHost: "")
        }
        return config
    }

    func save() {
        if let data = try? JSONEncoder().encode(self) {
            UserDefaults.standard.set(data, forKey: Self.storageKey)
        }
    }

    var isConfigured: Bool {
        !endpointURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

@MainActor
final class NumberLookupService {
    private let contactStore = CNContactStore()

    /// Normalizes a phone number, automatically expanding local 10-digit Jordan numbers
    /// starting with "07" or "06" (e.g. 0791234567 -> 962791234567).
    static func normalizeForLookup(_ raw: String, defaultCountryCode: String = "962") -> CXCallDirectoryPhoneNumber? {
        var digits = raw.filter { $0.isNumber }
        if digits.hasPrefix("00") {
            digits.removeFirst(2)
        } else if digits.hasPrefix("0") && digits.count >= 9 && digits.count <= 10 {
            digits.removeFirst()
            digits = defaultCountryCode + digits
        }
        guard digits.count >= 7, digits.count <= 15, let number = Int64(digits) else {
            return nil
        }
        return number
    }

    func lookup(rawInput: String, directoryEntries: [CallerEntry]) async -> LookupResult? {
        guard let normalized = Self.normalizeForLookup(rawInput) else {
            return nil
        }
        let formatted = "+\(normalized)"
        let regionInfo = Self.detectCarrierOrRegion(for: normalized)

        // 1. Check saved Caller ID directory first
        if let match = directoryEntries.first(where: { $0.phoneNumber == normalized }) {
            return LookupResult(
                normalizedNumber: normalized,
                formattedNumber: formatted,
                name: match.label,
                source: "Caller ID Directory",
                category: match.category,
                carrierOrRegion: regionInfo,
                isBlocked: match.isBlocked
            )
        }

        // 2. Check iPhone Contacts
        if let contactName = await searchContacts(for: normalized) {
            return LookupResult(
                normalizedNumber: normalized,
                formattedNumber: formatted,
                name: contactName,
                source: "iPhone Contacts",
                category: .personal,
                carrierOrRegion: regionInfo,
                isBlocked: false
            )
        }

        // 3. Check configured Online Caller ID API (if set in Lookup Settings)
        let config = OnlineLookupConfig.load()
        if config.isConfigured, let onlineName = await queryOnlineAPI(for: normalized, config: config) {
            return LookupResult(
                normalizedNumber: normalized,
                formattedNumber: formatted,
                name: onlineName,
                source: "Online Lookup API",
                category: .other,
                carrierOrRegion: regionInfo,
                isBlocked: false
            )
        }

        // 4. Fallback: unknown name, still return country/carrier info
        return LookupResult(
            normalizedNumber: normalized,
            formattedNumber: formatted,
            name: nil,
            source: "Not in Directory or Contacts",
            category: nil,
            carrierOrRegion: regionInfo,
            isBlocked: false
        )
    }

    private func queryOnlineAPI(for number: CXCallDirectoryPhoneNumber, config: OnlineLookupConfig) async -> String? {
        let numberString = String(number)
        let rawTemplate = config.endpointURL.trimmingCharacters(in: .whitespacesAndNewlines)
        let urlString: String
        if rawTemplate.contains("{number}") {
            urlString = rawTemplate.replacingOccurrences(of: "{number}", with: numberString)
        } else {
            let separator = rawTemplate.contains("?") ? "&" : "?"
            urlString = "\(rawTemplate)\(separator)phone=\(numberString)"
        }

        guard let url = URL(string: urlString) else { return nil }
        var request = URLRequest(url: url)
        request.timeoutInterval = 10

        let trimmedKey = config.apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedHost = config.rapidAPIHost.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedKey.isEmpty {
            if !trimmedHost.isEmpty {
                request.setValue(trimmedKey, forHTTPHeaderField: "X-RapidAPI-Key")
                request.setValue(trimmedHost, forHTTPHeaderField: "X-RapidAPI-Host")
            } else {
                request.setValue("Bearer \(trimmedKey)", forHTTPHeaderField: "Authorization")
            }
        }

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
                return nil
            }
            return Self.extractCallerName(from: data)
        } catch {
            return nil
        }
    }

    /// Extracts a caller name from common JSON response shapes (`name`, `callerName`,
    /// `caller_name`, `data.name`, `data[0].name`, `result.name`).
    private static func extractCallerName(from data: Data) -> String? {
        guard let json = try? JSONSerialization.jsonObject(with: data) else { return nil }

        func findName(in obj: Any) -> String? {
            if let dict = obj as? [String: Any] {
                for key in ["name", "callerName", "caller_name", "fullName", "full_name"] {
                    if let value = dict[key] as? String {
                        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
                        if !trimmed.isEmpty { return trimmed }
                    }
                }
                for nestedKey in ["data", "result", "caller", "person"] {
                    if let nested = dict[nestedKey], let found = findName(in: nested) {
                        return found
                    }
                }
            } else if let array = obj as? [Any] {
                for item in array {
                    if let found = findName(in: item) { return found }
                }
            }
            return nil
        }

        return findName(in: json)
    }

    private func searchContacts(for targetNumber: CXCallDirectoryPhoneNumber) async -> String? {
        let status = CNContactStore.authorizationStatus(for: .contacts)
        if status == .notDetermined {
            let granted = (try? await contactStore.requestAccess(for: .contacts)) ?? false
            guard granted else { return nil }
        } else if status != .authorized {
            return nil
        }

        let targetString = String(targetNumber)
        let targetSuffix = String(targetString.suffix(9))

        return await Task.detached(priority: .userInitiated) { [contactStore] in
            let keys: [CNKeyDescriptor] = [
                CNContactGivenNameKey as CNKeyDescriptor,
                CNContactFamilyNameKey as CNKeyDescriptor,
                CNContactOrganizationNameKey as CNKeyDescriptor,
                CNContactPhoneNumbersKey as CNKeyDescriptor
            ]
            let request = CNContactFetchRequest(keysToFetch: keys)
            var foundName: String?

            try? contactStore.enumerateContacts(with: request) { contact, stop in
                for phone in contact.phoneNumbers {
                    let digits = phone.value.stringValue.filter { $0.isNumber }
                    if digits == targetString || (digits.count >= 9 && digits.hasSuffix(targetSuffix)) {
                        let fullName = [contact.givenName, contact.familyName]
                            .map { $0.trimmingCharacters(in: .whitespaces) }
                            .filter { !$0.isEmpty }
                            .joined(separator: " ")
                        foundName = fullName.isEmpty ? contact.organizationName : fullName
                        if let foundName, !foundName.isEmpty {
                            stop.pointee = true
                            return
                        }
                    }
                }
            }
            return foundName
        }.value
    }

    static func detectCarrierOrRegion(for number: CXCallDirectoryPhoneNumber) -> String? {
        let s = String(number)
        if s.hasPrefix("962") {
            let local = String(s.dropFirst(3))
            if local.hasPrefix("79") { return "Jordan · Zain Mobile" }
            if local.hasPrefix("77") { return "Jordan · Orange Mobile" }
            if local.hasPrefix("78") { return "Jordan · Umniah Mobile" }
            if local.hasPrefix("6") { return "Jordan · Amman Landline" }
            if local.hasPrefix("2") { return "Jordan · North Landline" }
            if local.hasPrefix("3") { return "Jordan · South Landline" }
            if local.hasPrefix("5") { return "Jordan · Central Landline" }
            return "Jordan"
        }
        if s.hasPrefix("971") { return "United Arab Emirates" }
        if s.hasPrefix("966") { return "Saudi Arabia" }
        if s.hasPrefix("20") { return "Egypt" }
        if s.hasPrefix("965") { return "Kuwait" }
        if s.hasPrefix("974") { return "Qatar" }
        if s.hasPrefix("973") { return "Bahrain" }
        if s.hasPrefix("968") { return "Oman" }
        if s.hasPrefix("961") { return "Lebanon" }
        if s.hasPrefix("970") { return "Palestine" }
        if s.hasPrefix("44") { return "United Kingdom" }
        if s.hasPrefix("1") { return "United States / Canada" }
        return nil
    }
}
