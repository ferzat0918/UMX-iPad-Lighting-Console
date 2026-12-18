import Foundation
import Darwin

struct DiscoveredServer: Identifiable, Equatable {
    var id: String { "\(host):\(port)" }
    let host: String
    let port: Int
    let requiresLogin: Bool
    let summary: String
    let latencyMs: Int
}

@MainActor
final class LANDiscoveryService: ObservableObject {
    @Published var isScanning: Bool = false
    @Published var progress: Double = 0
    @Published var detectedSubnet: String = ""
    @Published var discovered: [DiscoveredServer] = []
    @Published var statusText: String = "准备扫描局域网"

    private var scanTask: Task<Void, Never>?

    func stopScan() {
        scanTask?.cancel()
        scanTask = nil
        isScanning = false
    }

    func scanLAN(
        port: Int = 8338,
        priorityHosts: [String] = [],
        onFirstFound: ((DiscoveredServer) -> Void)? = nil
    ) {
        stopScan()
        discovered = []
        progress = 0
        isScanning = true

        let localIPs = Self.localIPv4Addresses()
        let prefixes: [String] = Array(Set(localIPs.compactMap { ip -> String? in
            let parts = ip.split(separator: ".")
            guard parts.count == 4 else { return nil }
            return "\(parts[0]).\(parts[1]).\(parts[2])"
        })).sorted()

        if let firstPrefix = prefixes.first {
            detectedSubnet = "\(firstPrefix).0/24"
        } else {
            detectedSubnet = "未检测到 Wi-Fi 网段"
        }

        // Build deduplicated candidate list: priority hosts first, then full /24 subnet(s)
        var seen = Set<String>()
        var candidates: [String] = []

        func addHost(_ h: String) {
            let trimmed = h.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, !seen.contains(trimmed) else { return }
            seen.insert(trimmed)
            candidates.append(trimmed)
        }

        for h in priorityHosts { addHost(h) }
        addHost("127.0.0.1")

        for prefix in prefixes {
            for hostNum in 1...254 {
                addHost("\(prefix).\(hostNum)")
            }
        }

        // Fallback if simulator/device has no detected subnet
        if prefixes.isEmpty, let fallback = ConsoleDefaults.fallbackSubnet {
            for hostNum in 1...254 {
                addHost("\(fallback).\(hostNum)")
            }
            detectedSubnet = "\(fallback).0/24（默认）"
        }

        let total = max(1, candidates.count)
        statusText = "正在扫描 \(detectedSubnet)（端口 \(port)）..."

        scanTask = Task {
            var completed = 0
            var didTriggerFirst = false

            // Fast dedicated URLSession with short timeout for LAN probing
            let cfg = URLSessionConfiguration.ephemeral
            cfg.timeoutIntervalForRequest = 0.65
            cfg.timeoutIntervalForResource = 0.9
            cfg.httpMaximumConnectionsPerHost = 2
            let probeSession = URLSession(configuration: cfg)
            defer { probeSession.invalidateAndCancel() }

            let concurrencyLimit = 42
            var nextIndex = 0

            await withTaskGroup(of: DiscoveredServer?.self) { group in
                func enqueueNext() {
                    guard nextIndex < candidates.count, !Task.isCancelled else { return }
                    let host = candidates[nextIndex]
                    nextIndex += 1
                    group.addTask {
                        await Self.probe(host: host, port: port, session: probeSession)
                    }
                }

                for _ in 0..<min(concurrencyLimit, candidates.count) {
                    enqueueNext()
                }

                for await result in group {
                    if Task.isCancelled { break }
                    completed += 1
                    self.progress = Double(completed) / Double(total)

                    if let server = result {
                        if !self.discovered.contains(where: { $0.id == server.id }) {
                            self.discovered.append(server)
                        }
                        if !didTriggerFirst {
                            didTriggerFirst = true
                            onFirstFound?(server)
                        }
                    }

                    enqueueNext()
                }
            }

            if !Task.isCancelled {
                self.isScanning = false
                self.progress = 1.0
                if self.discovered.isEmpty {
                    self.statusText = "未在 \(self.detectedSubnet) 发现端口 \(port) 的灯光控制台"
                } else {
                    self.statusText = "扫描完成，发现 \(self.discovered.count) 台控制台主机"
                }
            }
        }
    }

    // MARK: - Single Host Probe

    private nonisolated static func probe(host: String, port: Int, session: URLSession) async -> DiscoveredServer? {
        guard let url = URL(string: "http://\(host):\(port)/api/state") else { return nil }
        var req = URLRequest(url: url)
        req.httpMethod = "GET"
        req.timeoutInterval = 0.65

        let start = Date()
        do {
            let (data, response) = try await session.data(for: req)
            guard let http = response as? HTTPURLResponse else { return nil }
            let latency = Int(Date().timeIntervalSince(start) * 1000)

            // 401 with JSON {"ok":false,"error":"未登录"} means valid console with password enabled
            if http.statusCode == 401 {
                if let text = String(data: data, encoding: .utf8), text.contains("未登录") {
                    return DiscoveredServer(
                        host: host,
                        port: port,
                        requiresLogin: true,
                        summary: "灯光控制台（需账号密码登录）",
                        latencyMs: latency
                    )
                }
                return nil
            }

            guard http.statusCode == 200 else { return nil }
            guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let state = json["state"] as? [String: Any],
                  let modules = state["modules"] as? [String: Any] else {
                return nil
            }

            // Build brief online hardware summary
            var tags: [String] = []
            if let lighting = modules["lighting"] as? [String: Any],
               let pages = lighting["pages"] as? [[String: Any]] {
                let namedCount = pages.reduce(0) { acc, pg in
                    let btns = pg["buttons"] as? [[String: Any]] ?? []
                    return acc + btns.filter { !(($0["name"] as? String) ?? "").trimmingCharacters(in: .whitespaces).isEmpty }.count
                }
                if namedCount > 0 { tags.append("灯光 \(namedCount) 键") }
            }
            if let devices = state["devices"] as? [String: Any] {
                if (devices["madrix"] as? [String: Any])?["connected"] as? Bool == true { tags.append("Madrix") }
                if (devices["arena"] as? [String: Any])?["connected"] as? Bool == true { tags.append("Arena") }
                if (devices["midi"] as? [String: Any])?["desktopConnected"] as? Bool == true { tags.append("控台在线") }
            }

            let summary = tags.isEmpty ? "灯光系统控制台在线" : tags.joined(separator: " · ")
            return DiscoveredServer(
                host: host,
                port: port,
                requiresLogin: false,
                summary: summary,
                latencyMs: latency
            )
        } catch {
            return nil
        }
    }

    // MARK: - Local IPv4 Interface Enumeration

    private nonisolated static func localIPv4Addresses() -> [String] {
        var addresses: [String] = []
        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddr) == 0, let firstAddr = ifaddr else { return addresses }
        defer { freeifaddrs(ifaddr) }

        var ptr: UnsafeMutablePointer<ifaddrs>? = firstAddr
        while let current = ptr {
            let interface = current.pointee
            let addrFamily = interface.ifa_addr.pointee.sa_family
            if addrFamily == UInt8(AF_INET) {
                let name = String(cString: interface.ifa_name)
                // Prefer Wi-Fi / Ethernet (en0, en1, en2...) and skip loopback / cellular
                if name.hasPrefix("en") {
                    var hostname = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                    if getnameinfo(
                        interface.ifa_addr,
                        socklen_t(interface.ifa_addr.pointee.sa_len),
                        &hostname,
                        socklen_t(hostname.count),
                        nil,
                        0,
                        NI_NUMERICHOST
                    ) == 0 {
                        let ip = String(cString: hostname)
                        if !ip.hasPrefix("127.") && !ip.hasPrefix("169.254.") {
                            addresses.append(ip)
                        }
                    }
                }
            }
            ptr = interface.ifa_next
        }
        return addresses
    }
}
