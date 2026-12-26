import Foundation

struct RoutePolicy: Decodable {
    let version: Int
    let hosts: [String]
    let home: URL
    let inbox: URL
    let messagePrefixes: [String]
    let authPrefixes: [String]
    let mediaPrefixes: [String]
    let featureRoutes: [String: [String]]
    let reservedProfiles: [String]

    enum Decision: Equatable {
        case messaging, content, authentication, restricted
    }

    static func load() throws -> (RoutePolicy, String) {
        guard let url = Bundle.main.url(forResource: "instagram-policy", withExtension: "json") else {
            throw CocoaError(.fileNoSuchFile)
        }
        let data = try Data(contentsOf: url)
        let policy = try JSONDecoder().decode(RoutePolicy.self, from: data)
        guard policy.version == 1,
              policy.decision(for: policy.inbox) == .messaging,
              policy.decision(for: policy.home) == .content,
              let json = String(data: data, encoding: .utf8) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        return (policy, json)
    }

    func decision(for url: URL, features: Set<String> = []) -> Decision {
        guard url.scheme?.lowercased() == "https",
              let host = url.host?.lowercased(), hosts.contains(host),
              url.user == nil, url.password == nil,
              url.port == nil || url.port == 443 else { return .restricted }
        // Reject encoded separators/dot segments rather than guessing how the server resolves them.
        let path = URLComponents(url: url, resolvingAgainstBaseURL: false)?.percentEncodedPath ?? ""
        guard !path.contains("%"), !path.contains("\\"),
              !path.split(separator: "/").contains(where: { $0 == "." || $0 == ".." }) else {
            return .restricted
        }
        if messagePrefixes.contains(where: { matches(path, prefix: $0) }) { return .messaging }
        if authPrefixes.contains(where: { matches(path, prefix: $0) }) { return .authentication }
        // Home is a navigational shell, even when posts and stories are hidden.
        if path.isEmpty || path == "/" { return .content }
        for (feature, prefixes) in featureRoutes where features.contains(feature) {
            if prefixes.contains(where: { matches(path, prefix: $0) }) { return .content }
        }
        if features.contains("reels"),
           path.range(of: #"^/[A-Za-z0-9._]{1,30}/reels?/[^/]+/?$"#, options: .regularExpression) != nil {
            return .content
        }
        if features.contains("profiles"),
           path.range(of: #"^/[A-Za-z0-9._]{1,30}/?$"#, options: .regularExpression) != nil {
            let name = path.trimmingCharacters(in: CharacterSet(charactersIn: "/")).lowercased()
            if !reservedProfiles.contains(name), name != ".", name != ".." { return .content }
        }
        return .restricted
    }

    private func matches(_ path: String, prefix: String) -> Bool {
        path == prefix || path.hasPrefix(prefix + "/")
    }
}
