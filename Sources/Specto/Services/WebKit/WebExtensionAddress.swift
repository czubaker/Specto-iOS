import Foundation
import WebKit

/// The address Specto gives an extension: where its pages and files load from, and with it the
/// origin the extension runs as.
///
/// Left alone, WebKit makes one up for every context it creates, `webkit-extension://` and a
/// random identifier: a new origin for the extension at every launch, under a scheme no
/// extension knows.
///
/// An extension made for Safari knows it is in WebKit by the scheme Safari gives it. Under
/// `webkit-extension` uBlock Origin Lite took the app for Chrome. It skipped what it does to
/// get around WebKit's bugs, and it turned on strict blocking, which it leaves out in Safari
/// because WebKit cannot run it. Those rules it adds for the session, at every launch, and
/// they carry the extension's address.
///
/// WebKit builds all of an extension's blocking rules into one file, 90 MB and more for
/// uBlock Origin Lite, and builds it anew whenever the rules are not the ones it built last:
/// it keeps a hash of them. With session rules that came and went, they never were. Every
/// launch built the file three times: for the rules without the session's, for the same again
/// when the extension reloaded them (its workaround for webkit.org/b/300236, asked for before
/// the first build had saved its hash), and for the rules with the session's. That is some
/// 300 MB written and minutes of work in a simulator, with no rule in force until the first
/// build was done. With Safari's scheme and an address that stays, the rules at launch are
/// the ones built last, and WebKit takes the file it has.
enum WebExtensionAddress {
    /// The scheme Safari gives its extensions.
    static let scheme = "safari-web-extension"

    /// The address of the extension Specto keeps under `id`, the same at every launch.
    ///
    /// Nothing for an ID that cannot be the host of a URL; WebKit's own address is used then.
    static func baseURL(forExtensionId id: String) -> URL? {
        let host = id.lowercased()
        guard !host.isEmpty,
              host.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-") })
        else { return nil }
        var components = URLComponents()
        components.scheme = Self.scheme
        components.host = host
        components.path = "/"
        return components.url
    }

    /// Gives a context that is not loaded yet the identity Specto keeps for its extension.
    ///
    /// The identifier is what WebKit files the extension's storage under; a new one at every
    /// launch, WebKit's default, would lose it.
    @available(macOS 15.4, *)
    @MainActor
    static func apply(to context: WKWebExtensionContext, extensionId id: String) {
        context.uniqueIdentifier = id
        // WebKit stops the app over an address it will not take: one under a scheme it loads
        // pages from itself, or under one the app has not registered for extensions.
        guard let baseURL = Self.baseURL(forExtensionId: id),
              !WKWebView.handlesURLScheme(Self.scheme)
        else { return }
        Self.registerScheme
        context.baseURL = baseURL
    }

    /// Tells WebKit, once, that extensions live under the scheme.
    @available(macOS 15.4, *)
    @MainActor
    private static let registerScheme: Void = WKWebExtension.MatchPattern.registerCustomURLScheme(WebExtensionAddress.scheme)
}
