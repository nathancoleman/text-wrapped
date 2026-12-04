import Contacts
import Foundation

/// Maps normalized phone numbers and emails to contact names, on device.
final class ContactResolver: @unchecked Sendable {
    private(set) var names: [String: String] = [:]

    func load() async {
        let status = CNContactStore.authorizationStatus(for: .contacts)
        var granted = status == .authorized
        #if os(iOS)
        granted = granted || status == .limited
        #endif
        if status == .notDetermined {
            granted = (try? await CNContactStore().requestAccess(for: .contacts)) ?? false
        }
        guard granted else { return }

        names = await Task.detached(priority: .userInitiated) {
            var map: [String: String] = [:]
            let keys = [
                CNContactGivenNameKey, CNContactFamilyNameKey, CNContactNicknameKey, CNContactOrganizationNameKey,
                CNContactPhoneNumbersKey, CNContactEmailAddressesKey,
            ] as [CNKeyDescriptor]
            let request = CNContactFetchRequest(keysToFetch: keys)
            try? CNContactStore().enumerateContacts(with: request) { contact, _ in
                let full = [contact.givenName, contact.familyName].filter { !$0.isEmpty }.joined(separator: " ")
                let name = full.isEmpty ? (contact.nickname.isEmpty ? contact.organizationName : contact.nickname) : full
                guard !name.isEmpty else { return }
                for phone in contact.phoneNumbers { map[Handle.normalize(phone.value.stringValue)] = name }
                for email in contact.emailAddresses { map[Handle.normalize(email.value as String)] = name }
            }
            return map
        }.value
    }

    func name(for handle: String) -> String {
        names[handle] ?? Handle.display(handle)
    }

    func firstName(for handle: String) -> String {
        guard let full = names[handle] else { return Handle.display(handle) }
        return full.split(separator: " ").first.map(String.init) ?? full
    }
}
