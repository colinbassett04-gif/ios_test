import Foundation

var failures = 0
func check<T: Equatable>(_ got: T, _ want: T, _ name: String) {
    let ok = got == want
    print("\(ok ? "ok   " : "FAIL ") \(name)" + (ok ? "" : ": got \(got), wanted \(want)"))
    if !ok { failures += 1 }
}
func n(_ s: String) -> String? { SiteRules.normalize(s)?.absoluteString }

check(n("example.com"), "https://example.com", "bare domain uses https")
check(n("  example.com/a?b=1 "), "https://example.com/a?b=1", "spaces trimmed, path kept")
check(n("http://example.com"), "http://example.com", "typed scheme kept")
check(n("192.168.1.5:8080"), "http://192.168.1.5:8080", "home network address uses http")
check(n("nas.local"), "http://nas.local", ".local uses http")
check(n("localhost:8123/x"), "http://localhost:8123/x", "localhost")
check(n("8.8.8.8"), "https://8.8.8.8", "public IP uses https")
check(n(""), nil, "empty rejected")
check(n("hello"), nil, "single word rejected")
check(n("two words.com"), nil, "spaces rejected")
check(n("ftp://example.com"), nil, "ftp rejected")
check(n("file:///etc/hosts"), nil, "file rejected")

func same(_ a: String, _ b: String) -> Bool { SiteRules.sameSite(URL(string: a), URL(string: b)) }
check(same("https://example.com", "https://www.example.com/x"), true, "www is the same site")
check(same("https://a.example.co.uk", "https://b.example.co.uk"), true, "co.uk subdomains match")
check(same("https://one.co.uk", "https://two.co.uk"), false, "different co.uk sites differ")
check(same("https://one.github.io", "https://two.github.io"), false, "shared hosting differs")
check(same("https://example.com", "https://notexample.com"), false, "lookalike differs")
check(same("https://example.com", "https://example.com.evil.net"), false, "embedded name differs")
check(same("http://192.168.1.5", "http://192.168.1.6"), false, "different IPs differ")
check(same("http://192.168.1.5:80", "http://192.168.1.5:81"), true, "same IP, other port")

print(failures == 0 ? "ALL PASSED" : "\(failures) FAILED")
exit(failures == 0 ? 0 : 1)
