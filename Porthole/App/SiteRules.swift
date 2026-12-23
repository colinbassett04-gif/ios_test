import Foundation

/// Address handling with no UI code, so it can be tested on its own.
enum SiteRules {
    /// Turns what someone types ("example.com", "192.168.1.5:8080") into a web address.
    static func normalize(_ text: String) -> URL? {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty, !t.contains(where: \.isWhitespace) else { return nil }
        if t.contains("://") { return valid(t) }
        guard let guess = valid("https://" + t), let host = guess.host else { return nil }
        guard host.contains(".") || host.contains(":") || host == "localhost" else { return nil }
        return isLocal(host) ? valid("http://" + t) : guess
    }

    private static func valid(_ s: String) -> URL? {
        guard let u = URL(string: s), let scheme = u.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              let host = u.host, !host.isEmpty else { return nil }
        return u
    }

    static func isIP(_ host: String) -> Bool {
        if host.contains(":") { return true }
        let p = host.split(separator: ".", omittingEmptySubsequences: false)
        return p.count == 4 && p.allSatisfy { UInt8($0) != nil }
    }

    /// Devices on a home network usually only offer plain http.
    static func isLocal(_ host: String) -> Bool {
        let h = host.lowercased()
        if h == "localhost" || h.hasSuffix(".local") || h.hasSuffix(".lan") { return true }
        guard isIP(h), !h.contains(":") else { return false }
        let p = h.split(separator: ".").compactMap { Int($0) }
        return p[0] == 10 || p[0] == 127 || (p[0] == 192 && p[1] == 168)
            || (p[0] == 172 && (16...31).contains(p[1]))
            || (p[0] == 100 && (64...127).contains(p[1]))
    }

    private static let countrySecondLevel: Set<String> =
        ["co", "com", "org", "net", "gov", "edu", "ac", "go", "ne", "or", "gob"]
    private static let sharedHosts: Set<String> =
        ["github.io", "gitlab.io", "vercel.app", "netlify.app", "pages.dev", "workers.dev",
         "web.app", "firebaseapp.com", "herokuapp.com", "blogspot.com", "fly.dev", "duckdns.org",
         "ts.net"]

    /// The part of a host that identifies one site: "m.shop.example.co.uk" gives "example.co.uk".
    static func siteKey(_ host: String) -> String {
        let h = host.lowercased()
        if isIP(h) { return h }
        let p = h.split(separator: ".").map(String.init)
        guard p.count > 2 else { return p.joined(separator: ".") }
        let lastTwo = p.suffix(2).joined(separator: ".")
        let wide = sharedHosts.contains(lastTwo)
            || (p[p.count - 1].count == 2 && countrySecondLevel.contains(p[p.count - 2]))
        return p.suffix(wide ? 3 : 2).joined(separator: ".")
    }

    static func sameSite(_ a: URL?, _ b: URL?) -> Bool {
        guard let x = a?.host, let y = b?.host else { return false }
        return siteKey(x) == siteKey(y)
    }
}
