import Contacts
import Foundation

/// Builds the name-to-number list the watch needs to place a call by name. It goes to the watch over the Bluetooth link
/// and nowhere else.
enum ContactsSender {
    static let enabledKey = "sendContactsToWatch"
    static var enabled: Bool { UserDefaults.standard.bool(forKey: enabledKey) }

    /// Asks for permission once, then remembers the choice so later syncs refresh the list quietly.
    static func enable() async -> Bool {
        let ok = (try? await CNContactStore().requestAccess(for: .contacts)) ?? false
        UserDefaults.standard.set(ok, forKey: enabledKey)
        return ok
    }

    /// One "name<TAB>number" line per name, using each contact's first number; nicknames and full names both resolve.
    static func payload() -> Data? {
        guard enabled, CNContactStore.authorizationStatus(for: .contacts) == .authorized else { return nil }
        let keys: [CNKeyDescriptor] = [CNContactGivenNameKey, CNContactFamilyNameKey, CNContactNicknameKey, CNContactPhoneNumbersKey] as [CNKeyDescriptor]
        var lines: [String] = []
        let request = CNContactFetchRequest(keysToFetch: keys)
        try? CNContactStore().enumerateContacts(with: request) { c, _ in
            guard let raw = c.phoneNumbers.first?.value.stringValue else { return }
            let number = raw.filter { $0.isNumber || $0 == "+" }
            guard number.count >= 3 else { return }
            let full = [c.givenName, c.familyName].filter { !$0.isEmpty }.joined(separator: " ")
            for name in Set([full, c.givenName, c.nickname]) where !name.isEmpty { lines.append("\(name)\t\(number)") }
        }
        return lines.isEmpty ? nil : Data(lines.joined(separator: "\n").utf8)
    }
}
