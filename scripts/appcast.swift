// Adds a release to Tunnel's list of versions for in-app updates, site/appcast.xml (decision D46).
// It signs the disk image with Tunnel's update key (Ed25519: the signature Sparkle checks with
// SUPublicEDKey from app/Info.plist), checks that signature the way Sparkle will, and puts the
// new version at the top of the list; older ones stay. Run from the repository's top.
//
//   swift scripts/appcast.swift <disk image> <build number> <version name> <release tag> <notes.html>
//   e.g. swift scripts/appcast.swift build/Tunnel-0.1.0-beta.6.dmg 6 "0.1.0 Beta 6" v0.1.0-beta.6 notes.html
//
// For a test: APPCAST_FILE (where to write the list) and APPCAST_URL (where the disk image is served).
import CryptoKit
import Foundation

let args = CommandLine.arguments
guard args.count == 6 else {
    print("usage: swift scripts/appcast.swift <disk image> <build number> <version name> <release tag> <notes.html>")
    exit(1)
}
let image = URL(fileURLWithPath: args[1]), build = args[2], name = args[3], tag = args[4]
let environment = ProcessInfo.processInfo.environment
let keyFile = environment["UPDATE_KEY_FILE"]
    ?? URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
        .deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("Keys and Secrets/tunnel-update-key.txt").path
guard let keyText = try? String(contentsOfFile: keyFile, encoding: .utf8),
      let raw = Data(base64Encoded: keyText.trimmingCharacters(in: .whitespacesAndNewlines)),
      let key = try? Curve25519.Signing.PrivateKey(rawRepresentation: raw) else {
    print("No update key at \(keyFile): run scripts/make-update-key.swift first."); exit(1)
}

let data = try Data(contentsOf: image)
let signature = try key.signature(for: data)
// The same check Sparkle makes, with the public key the app carries.
guard let info = NSDictionary(contentsOfFile: "app/Info.plist"), let published = info["SUPublicEDKey"] as? String,
      let publicRaw = Data(base64Encoded: published),
      let publicKey = try? Curve25519.Signing.PublicKey(rawRepresentation: publicRaw),
      publicKey.isValidSignature(signature, for: data) else {
    print("The signature doesn't check out with SUPublicEDKey in app/Info.plist: is it the same key?"); exit(1)
}

let url = environment["APPCAST_URL"] ?? "https://github.com/siddharthrath1999/Tunnel/releases/download/\(tag)/\(image.lastPathComponent)"
let notes = try String(contentsOfFile: args[5], encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines)
let date: String = {
    let format = DateFormatter()
    format.locale = Locale(identifier: "en_US_POSIX")
    format.timeZone = TimeZone(identifier: "UTC")
    format.dateFormat = "EEE, dd MMM yyyy HH:mm:ss Z"
    return format.string(from: Date())
}()
let item = """
        <item>
          <title>Tunnel \(name)</title>
          <pubDate>\(date)</pubDate>
          <sparkle:version>\(build)</sparkle:version>
          <sparkle:shortVersionString>\(name)</sparkle:shortVersionString>
          <sparkle:minimumSystemVersion>26.0</sparkle:minimumSystemVersion>
          <description><![CDATA[\(notes)]]></description>
          <enclosure url="\(url)" length="\(data.count)" type="application/x-apple-diskimage" sparkle:edSignature="\(signature.base64EncodedString())"/>
        </item>

    """

let file = environment["APPCAST_FILE"] ?? "site/appcast.xml"
var list = (try? String(contentsOfFile: file, encoding: .utf8)) ?? """
    <?xml version="1.0" encoding="utf-8"?>
    <!-- Tunnel's versions, newest first, for in-app updates (Sparkle). Written by scripts/appcast.swift. -->
    <rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
      <channel>
        <title>Tunnel</title>
        <link>https://siddharthrath1999.github.io/Tunnel/</link>
        <description>Free video player for Mac</description>
        <language>en</language>
        <!-- versions -->
      </channel>
    </rss>

    """
// The same build again (the release was remade): its old entry goes.
let old = try NSRegularExpression(pattern: "(?s)    <item>(?:(?!</item>).)*<sparkle:version>\(build)</sparkle:version>.*?</item>\\n\\n?")
list = old.stringByReplacingMatches(in: list, range: NSRange(list.startIndex..., in: list), withTemplate: "")
guard let marker = list.range(of: "<!-- versions -->\n") else { print("\(file) has no <!-- versions --> line"); exit(1) }
list.insert(contentsOf: item, at: marker.upperBound)
try list.write(toFile: file, atomically: true, encoding: .utf8)
print("added Tunnel \(name) (build \(build), \(data.count) bytes, signed) to \(file)")
