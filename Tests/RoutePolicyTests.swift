import Foundation

@main
enum RoutePolicyTests {
    static func main() throws {
        let data = try Data(contentsOf: URL(fileURLWithPath: "QuietInbox/Resources/instagram-policy.json"))
        let policy = try JSONDecoder().decode(RoutePolicy.self, from: data)
        func decision(_ path: String, _ features: Set<String> = []) -> RoutePolicy.Decision {
            policy.decision(for: URL(string: path, relativeTo: policy.home)!.absoluteURL, features: features)
        }
        assert(decision("/") == .content)
        assert(decision("/direct/inbox/") == .messaging)
        assert(decision("/p/123/") == .restricted)
        assert(decision("/stories/friend/1/") == .restricted)
        assert(decision("/reels/") == .restricted)
        assert(decision("/search/") == .restricted)
        assert(decision("/reels/", ["reels"]) == .content)
        assert(decision("/explore/", ["explore"]) == .content)
        assert(decision("/search/", ["explore"]) == .content)
        assert(decision("/search/", ["profiles"]) == .restricted)
        assert(decision("/direct/inbox/", ["reels", "explore"]) == .messaging)
        assert(decision("/", ["reels", "explore"]) == .content)
        print("Native route checks passed.")
    }
}
