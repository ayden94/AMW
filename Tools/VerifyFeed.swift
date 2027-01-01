import CryptoKit
import Foundation

enum VerificationFailure: Error { case invalidFeed, invalidArchive }

let directory = URL(fileURLWithPath: CommandLine.arguments[1])
let version = CommandLine.arguments[2]
let filename = "AMW-\(version)-arm64.dmg"
let xml = try Data(contentsOf: directory.appendingPathComponent("appcast.xml"))
let archive = try Data(contentsOf: directory.appendingPathComponent(filename))
guard let key = Data(base64Encoded: "RxkJnQJB3dpmYgYe1zJ5VKWHIy7ienmZnOAqNvpMiD0=") else {
    throw VerificationFailure.invalidFeed
}
let publicKey = try Curve25519.Signing.PublicKey(rawRepresentation: key)
guard let split = xml.range(of: Data("<!-- sparkle-signatures:".utf8)),
      let footer = String(data: xml[split.lowerBound...], encoding: .utf8),
      let signature = footer.split(separator: "\n").first(where: { $0.hasPrefix("edSignature: ") }),
      let bytes = Data(base64Encoded: String(signature.dropFirst("edSignature: ".count))),
      publicKey.isValidSignature(bytes, for: xml[..<split.lowerBound]) else {
    throw VerificationFailure.invalidFeed
}
let document = try XMLDocument(data: xml[..<split.lowerBound])
let channel = document.rootElement()?.elements(forName: "channel").first
let item = channel?.elements(forName: "item").first
guard channel?.elements(forName: "sparkle:bundleIdentifier").first?.stringValue == "io.github.ayden94.AMW",
      item?.elements(forName: "sparkle:shortVersionString").first?.stringValue == version,
      let enclosure = item?.elements(forName: "enclosure").first,
      enclosure.attribute(forName: "url")?.stringValue == "https://github.com/ayden94/AMW/releases/download/v\(version)/\(filename)",
      enclosure.attribute(forName: "length")?.stringValue == String(archive.count),
      let encoded = enclosure.attribute(forName: "sparkle:edSignature")?.stringValue,
      let dmgSignature = Data(base64Encoded: encoded),
      publicKey.isValidSignature(dmgSignature, for: archive) else {
    throw VerificationFailure.invalidArchive
}
print("Verified signed feed and AMW \(version) archive")
