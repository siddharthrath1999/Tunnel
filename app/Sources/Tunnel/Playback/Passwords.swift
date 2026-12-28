// The passwords of servers in the library, in the viewer's own keychain (D97). Only Tunnel may read them: any other
// program has to ask the viewer. macOS counts every new version of Tunnel as another program, as it carries no
// Apple certificate, so after an update macOS asks once whether it may. Tunnel lets it ask only when the viewer
// is connecting anyway; by itself it takes what it gets without a word.
import Foundation
import Security

enum Passwords {
    enum Kept: Equatable {
        case none
        /// It's there, but macOS wants to ask the viewer first.
        case behindAQuestion
        case password(String)
    }

    /// (Self-tests have a keychain of their own, and never look into the viewer's.)
    private static let own: SecKeychain? = SelfTest.enabled ? ProcessInfo.processInfo.environment["TUNNEL_KEYCHAIN"].flatMap(Old.open) : nil
    private static let isOff = SelfTest.enabled && own == nil
    private static let lock = NSLock()

    private static func item(_ server: String) -> [CFString: Any] {
        [kSecClass: kSecClassGenericPassword, kSecAttrService: "Tunnel server", kSecAttrAccount: server]
    }

    private static func search(_ server: String) -> [CFString: Any] {
        var item = item(server)
        if let own { item[kSecMatchSearchList] = [own] }
        return item
    }

    private static func read(_ server: String) -> Kept {
        var wanted = search(server), found: CFTypeRef?
        wanted[kSecReturnData] = true
        return switch SecItemCopyMatching(wanted as CFDictionary, &found) {
        case errSecSuccess: (found as? Data).flatMap { String(data: $0, encoding: .utf8) }.flatMap { $0.isEmpty ? nil : .password($0) } ?? .none
        case errSecItemNotFound: .none
        default: .behindAQuestion
        }
    }

    /// What there is for a server ("sftp://anna@nas.local"), without macOS asking the viewer anything.
    static func quietly(for server: String) -> Kept { isOff ? .none : quietly { read(server) } }

    /// The same, but macOS may ask the viewer whether Tunnel may read it: never on the main thread.
    static func asking(for server: String) -> String? {
        if SelfTest.enabled { return if case .password(let word) = quietly(for: server) { word } else { nil } } // (a test asks nobody)
        if case .password(let word) = read(server) { return word }
        return nil
    }

    /// Keeps it, in place of the one there was. False when the keychain won't take it.
    @discardableResult
    static func keep(_ password: String, for server: String) -> Bool {
        guard !isOff else { return false }
        return quietly {
            let word = Data(password.utf8)
            // (One that another version of Tunnel left can't be taken out without a question, but it can be written over.)
            let gone = SecItemDelete(search(server) as CFDictionary)
            if gone != errSecSuccess, gone != errSecItemNotFound {
                return SecItemUpdate(search(server) as CFDictionary, [kSecValueData: word] as CFDictionary) == errSecSuccess
            }
            var new = item(server)
            new[kSecValueData] = word
            new[kSecAttrLabel] = "Tunnel: " + server.replacing(#/^\w+:\/\//#, with: "")
            new[kSecAttrDescription] = "server password"
            if let own { new[kSecUseKeychain] = own }
            return SecItemAdd(new as CFDictionary, nil) == errSecSuccess
        }
    }

    /// The server left the library. (One another version of Tunnel left is emptied, if macOS won't let go of it.)
    static func forget(_ server: String) {
        guard !isOff else { return }
        quietly {
            let gone = SecItemDelete(search(server) as CFDictionary)
            if gone != errSecSuccess, gone != errSecItemNotFound { SecItemUpdate(search(server) as CFDictionary, [kSecValueData: Data()] as CFDictionary) }
        }
    }

    /// macOS asks nobody anything while this runs: what would need a question fails.
    private static func quietly<T>(_ work: () -> T) -> T {
        lock.withLock {
            Old.mayAsk(false)
            defer { Old.mayAsk(true) }
            return work()
        }
    }
}

/// The Mac's own keychain has only these older calls for keeping quiet. (Reached this way, the compiler doesn't
/// remind of their age at each build.)
private protocol OldKeychain {
    static func setMayAsk(_ on: Bool)
    static func openOne(_ path: String) -> SecKeychain?
}

private enum Old: OldKeychain {
    static func mayAsk(_ on: Bool) { (Old.self as OldKeychain.Type).setMayAsk(on) }
    static func open(_ path: String) -> SecKeychain? { (Old.self as OldKeychain.Type).openOne(path) }

    @available(*, deprecated) static func setMayAsk(_ on: Bool) { SecKeychainSetUserInteractionAllowed(on) }
    @available(*, deprecated) static func openOne(_ path: String) -> SecKeychain? {
        var chain: SecKeychain?
        return SecKeychainOpen(path, &chain) == errSecSuccess ? chain : nil
    }
}
