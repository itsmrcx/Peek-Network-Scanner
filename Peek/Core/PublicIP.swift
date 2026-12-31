import Foundation

/// Looks up the public IP address as seen from the internet, via ipify's free HTTPS endpoint.
enum PublicIP {
    static func fetch(using session: URLSession = .shared) async -> String? {
        guard let url = URL(string: "https://api.ipify.org?format=json") else { return nil }
        var request = URLRequest(url: url)
        request.timeoutInterval = 6
        request.cachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        request.setValue("Peek/1.0 (iOS)", forHTTPHeaderField: "User-Agent")
        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else { return nil }
            struct Payload: Decodable { let ip: String }
            let payload = try JSONDecoder().decode(Payload.self, from: data)
            let trimmed = payload.ip.trimmingCharacters(in: .whitespacesAndNewlines)
            guard IPv4Address(trimmed) != nil || trimmed.contains(":") else { return nil }
            return trimmed
        } catch {
            return nil
        }
    }
}
