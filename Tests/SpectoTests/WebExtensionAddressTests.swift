import Foundation
import Testing
import WebKit
@testable import Specto

// MARK: - WebExtensionAddressTests

@Suite(.serialized, .tags(.service))
@MainActor
struct WebExtensionAddressTests {
    private let id = "A90FC309-1C13-4413-9161-7238FE888235"

    @Test("An extension's address is Safari's scheme and Specto's ID for it, the same every time")
    func addressIsStable() {
        let address = WebExtensionAddress.baseURL(forExtensionId: self.id)

        #expect(address?.absoluteString == "safari-web-extension://a90fc309-1c13-4413-9161-7238fe888235/")
        #expect(address == WebExtensionAddress.baseURL(forExtensionId: self.id))
        #expect(address != WebExtensionAddress.baseURL(forExtensionId: "0B6D1E53-7F0A-4C55-9D3C-2E1B8A7C4F10"))
    }

    @Test("An ID that cannot be a host has no address", arguments: [
        "",
        "with space",
        "a/b",
        "a:b",
        "a.b",
        "a?b",
        "ид",
    ])
    func rejectsUnusableIDs(id: String) {
        #expect(WebExtensionAddress.baseURL(forExtensionId: id) == nil)
    }

    @Test("The scheme is not one WebKit loads pages from, which it would refuse for an extension")
    func schemeIsFreeForExtensions() {
        #expect(!WKWebView.handlesURLScheme(WebExtensionAddress.scheme))
    }

    @Test("A context takes the ID and the address before it loads")
    func appliesIdentityToContext() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("WebExtensionAddressTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let manifest: [String: Any] = [
            "manifest_version": 3,
            "name": "Address Test",
            "description": "Test extension",
            "version": "1.0",
        ]
        try JSONSerialization.data(withJSONObject: manifest, options: [.sortedKeys])
            .write(to: directory.appendingPathComponent("manifest.json"))
        let webExtension = try await WKWebExtension(resourceBaseURL: directory)

        let first = WKWebExtensionContext(for: webExtension)
        let second = WKWebExtensionContext(for: webExtension)
        // What WebKit does by itself: an address of its own for every context.
        #expect(first.baseURL != second.baseURL)

        WebExtensionAddress.apply(to: first, extensionId: self.id)
        WebExtensionAddress.apply(to: second, extensionId: self.id)

        #expect(first.uniqueIdentifier == self.id)
        #expect(first.baseURL.scheme == "safari-web-extension")
        #expect(first.baseURL.host() == "a90fc309-1c13-4413-9161-7238fe888235")
        #expect(first.baseURL == second.baseURL)
    }
}
