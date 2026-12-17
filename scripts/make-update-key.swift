// Makes Tunnel's update-signing key (decision D46), once: an Ed25519 key, the kind Sparkle
// checks updates with. The private half goes to "Keys and Secrets/tunnel-update-key.txt" beside
// the projects folder (or UPDATE_KEY_FILE), readable only by this Mac's user, and is never shown,
// printed or committed. The public half is printed, for SUPublicEDKey in app/Info.plist. Run
// again, it prints the public half of the key that's already there.
//
//   swift scripts/make-update-key.swift      (from the repository's top)
import CryptoKit
import Foundation

let file = ProcessInfo.processInfo.environment["UPDATE_KEY_FILE"]
    ?? URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
        .deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("Keys and Secrets/tunnel-update-key.txt").path

let key: Curve25519.Signing.PrivateKey
if let text = try? String(contentsOfFile: file, encoding: .utf8),
   let raw = Data(base64Encoded: text.trimmingCharacters(in: .whitespacesAndNewlines)) {
    key = try Curve25519.Signing.PrivateKey(rawRepresentation: raw)
    print("using the update key already in \(file)")
} else {
    key = Curve25519.Signing.PrivateKey()
    FileManager.default.createFile(atPath: file, contents: Data(key.rawRepresentation.base64EncodedString().utf8),
                                   attributes: [.posixPermissions: 0o600])
    print("made a new update key in \(file)")
}
print("SUPublicEDKey: \(key.publicKey.rawRepresentation.base64EncodedString())")
