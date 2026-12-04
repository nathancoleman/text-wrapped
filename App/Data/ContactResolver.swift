import Contacts
import Foundation

/// Maps normalized phone numbers and emails to contact names, on device.
final class ContactResolver: @unchecked Sendable {
    private(set) var names: [String: String] = [:]
    /// Handle → contact identifier, so photos can be fetched only when a wrap needs them.
    private(set) var contactIDs: [String: String] = [:]
    /// Handle → the handle that stands for that contact (all of a person's numbers and emails share one).
    private(set) var canonicalHandles: [String: String] = [:]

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

        let (names, ids) = await Task.detached(priority: .userInitiated) {
            var map: [String: String] = [:]
            var ids: [String: String] = [:]
            let keys = [
                CNContactGivenNameKey, CNContactFamilyNameKey, CNContactNicknameKey, CNContactOrganizationNameKey,
                CNContactPhoneNumbersKey, CNContactEmailAddressesKey,
            ] as [CNKeyDescriptor]
            let request = CNContactFetchRequest(keysToFetch: keys)
            try? CNContactStore().enumerateContacts(with: request) { contact, _ in
                let full = [contact.givenName, contact.familyName].filter { !$0.isEmpty }.joined(separator: " ")
                let name = full.isEmpty ? (contact.nickname.isEmpty ? contact.organizationName : contact.nickname) : full
                guard !name.isEmpty else { return }
                for phone in contact.phoneNumbers {
                    map[Handle.normalize(phone.value.stringValue)] = name
                    ids[Handle.normalize(phone.value.stringValue)] = contact.identifier
                }
                for email in contact.emailAddresses {
                    map[Handle.normalize(email.value as String)] = name
                    ids[Handle.normalize(email.value as String)] = contact.identifier
                }
            }
            return (map, ids)
        }.value
        self.names = names
        contactIDs = ids
        var byContact: [String: [String]] = [:]
        for (handle, id) in ids { byContact[id, default: []].append(handle) }
        var canonical: [String: String] = [:]
        for handles in byContact.values {
            let rep = handles.sorted().first!
            for h in handles { canonical[h] = rep }
        }
        canonicalHandles = canonical
    }

    func canonical(_ handle: String) -> String { canonicalHandles[handle] ?? handle }

    /// The small contact photo Messages shows in its list.
    func thumbnail(for handle: String) -> Data? {
        guard let id = contactIDs[handle] else { return nil }
        let keys = [CNContactThumbnailImageDataKey, CNContactImageDataAvailableKey] as [CNKeyDescriptor]
        return (try? CNContactStore().unifiedContact(withIdentifier: id, keysToFetch: keys))?.thumbnailImageData
    }

    /// The contact photo for a handle, downscaled for embedding in a wrap.
    func photo(for handle: String) -> Data? {
        guard let id = contactIDs[handle] else { return nil }
        let keys = [CNContactImageDataKey, CNContactThumbnailImageDataKey] as [CNKeyDescriptor]
        guard let contact = try? CNContactStore().unifiedContact(withIdentifier: id, keysToFetch: keys) else { return nil }
        return (contact.imageData ?? contact.thumbnailImageData).flatMap { PhotoLoader.jpegData($0, maxPixel: 480) }
    }

    /// Your own photo: the "My Card" photo on the Mac, or the one picked in the app on iPhone
    /// (iOS doesn't let apps read your own contact card).
    func myPhoto() -> Data? {
        #if os(macOS)
        let keys = [CNContactImageDataKey, CNContactThumbnailImageDataKey] as [CNKeyDescriptor]
        if let me = try? CNContactStore().unifiedMeContactWithKeys(toFetch: keys),
           let data = me.imageData ?? me.thumbnailImageData {
            return PhotoLoader.jpegData(data, maxPixel: 480)
        }
        return nil
        #else
        return try? Data(contentsOf: Self.myPhotoURL)
        #endif
    }

    static var myPhotoURL: URL { URL.applicationSupportDirectory.appending(path: "me.jpg") }

    func name(for handle: String) -> String {
        names[handle] ?? Handle.display(handle)
    }

    func firstName(for handle: String) -> String {
        guard let full = names[handle] else { return Handle.display(handle) }
        return full.split(separator: " ").first.map(String.init) ?? full
    }
}
