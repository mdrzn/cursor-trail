// Verify both signatures independently, without accessing the signing account.
import Foundation
import CryptoKit

func verify(_ folder: URL, _ bundle: URL) throws {
    let plist = try Data(contentsOf: bundle.appendingPathComponent("Contents/Info.plist"))
    let meta = try PropertyListSerialization.propertyList(from: plist, format: nil) as! [String:Any]
    let key = try Curve25519.Signing.PublicKey(rawRepresentation: Data(base64Encoded: meta["SUPublicEDKey"] as! String)!)
    let version = meta["CFBundleVersion"] as! String
    let xml = try Data(contentsOf: folder.appendingPathComponent("appcast.xml"))
    let archive = try Data(contentsOf: folder.appendingPathComponent("CursorTrail.zip"))
    let marker = Data("<!-- sparkle-signatures:".utf8)
    guard let split = xml.range(of: marker, options:.backwards)?.lowerBound else {throw CocoaError(.fileReadCorruptFile)}
    let signed = xml.prefix(split)
    let trailer = String(decoding:xml.suffix(from:split),as:UTF8.self)
    let text = String(decoding:signed,as:UTF8.self)
    func signature(_ source:String, _ start:String, _ end:String) throws -> Data {
        guard let pos=source.range(of:start)?.upperBound,
              let last=source[pos...].range(of:end)?.lowerBound,
              let sig=Data(base64Encoded:String(source[pos..<last])) else {throw CocoaError(.fileReadCorruptFile)}
        return sig
    }
    let feedSig = try signature(trailer,"edSignature: ","\n")
    let archiveSig = try signature(text,"sparkle:edSignature=\"","\"")
    guard key.isValidSignature(feedSig,for:signed),
        trailer.contains("length: \(signed.count)\n"),
        text.contains("<sparkle:version>\(version)</sparkle:version>"),
        text.contains("url=\"https://github.com/mdrzn/cursor-trail/releases/download/v\(version)/CursorTrail.zip\""),
        text.contains("length=\"\(archive.count)\""),
        key.isValidSignature(archiveSig,for:archive),
        !key.isValidSignature(archiveSig,for:archive + Data([0])),
        !key.isValidSignature(feedSig,for:signed + Data([0])) else {throw CocoaError(.fileReadCorruptFile)}
    print("Verified signed feed and ZIP for \(version). Altered feed and archive rejected.")
}
try verify(URL(fileURLWithPath:CommandLine.arguments[1]),URL(fileURLWithPath:CommandLine.arguments[2]))
