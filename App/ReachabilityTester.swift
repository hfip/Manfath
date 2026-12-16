import Foundation
import Darwin

/// One line of the reachability test result.
struct CheckResult: Identifiable {
    let id = UUID()
    let title: String
    let detail: String
    let passed: Bool
}

/// Real on-device checks that the local tunnel is carrying packets:
/// 1. a `utun` interface with a 10.7.x address exists, and
/// 2. a UDP datagram sent to 10.7.0.1 on our own bound port comes back
///    through the tunnel (source/destination swapped by the extension).
enum ReachabilityTester {

    static func run(completion: @escaping ([CheckResult]) -> Void) {
        DispatchQueue.global(qos: .userInitiated).async {
            let results = [checkTunnelInterface(), checkUDPLoopback()]
            DispatchQueue.main.async {
                completion(results)
            }
        }
    }

    // MARK: - Interface check

    private static func checkTunnelInterface() -> CheckResult {
        let title = L10n.text("check.interface.title")
        var interfaces: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&interfaces) == 0, let first = interfaces else {
            return CheckResult(title: title,
                               detail: L10n.text("check.interface.readFailed"),
                               passed: false)
        }
        defer { freeifaddrs(interfaces) }

        var found: [String] = []
        var pointer: UnsafeMutablePointer<ifaddrs>? = first
        while let current = pointer {
            let entry = current.pointee
            pointer = entry.ifa_next
            guard let address = entry.ifa_addr,
                  address.pointee.sa_family == sa_family_t(AF_INET) else {
                continue
            }
            let name = String(cString: entry.ifa_name)
            guard name.hasPrefix("utun") else { continue }

            var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            let result = getnameinfo(address, socklen_t(address.pointee.sa_len),
                                     &host, socklen_t(host.count),
                                     nil, 0, NI_NUMERICHOST)
            if result == 0 {
                found.append("\(name): \(String(cString: host))")
            }
        }

        let tunnelInterfaces = found.filter { $0.contains("10.7.") }
        if tunnelInterfaces.isEmpty {
            return CheckResult(title: title,
                               detail: found.isEmpty
                                   ? L10n.text("check.interface.none")
                                   : L10n.format("check.interface.wrongAddress", found.joined(separator: ", ")),
                               passed: false)
        }
        return CheckResult(title: title,
                           detail: tunnelInterfaces.joined(separator: ", "),
                           passed: true)
    }

    // MARK: - UDP loopback check

    private static func checkUDPLoopback() -> CheckResult {
        let title = L10n.text("check.udp.title")
        let payload = Array("manfath-ping-\(UInt32.random(in: 0...UInt32.max))".utf8)

        let fd = socket(AF_INET, SOCK_DGRAM, 0)
        guard fd >= 0 else {
            return CheckResult(title: title,
                               detail: L10n.format("check.udp.socketFailed", errno),
                               passed: false)
        }
        defer { close(fd) }

        // Bind an ephemeral port on all interfaces.
        var bindAddress = sockaddr_in()
        bindAddress.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        bindAddress.sin_family = sa_family_t(AF_INET)
        bindAddress.sin_port = 0
        bindAddress.sin_addr.s_addr = INADDR_ANY.bigEndian
        let bindResult = withUnsafePointer(to: &bindAddress) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockaddrPointer in
                bind(fd, sockaddrPointer, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        guard bindResult == 0 else {
            return CheckResult(title: title,
                               detail: L10n.format("check.udp.bindFailed", errno),
                               passed: false)
        }

        // Learn the chosen port.
        var boundAddress = sockaddr_in()
        var boundLength = socklen_t(MemoryLayout<sockaddr_in>.size)
        let nameResult = withUnsafeMutablePointer(to: &boundAddress) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockaddrPointer in
                getsockname(fd, sockaddrPointer, &boundLength)
            }
        }
        guard nameResult == 0 else {
            return CheckResult(title: title,
                               detail: L10n.format("check.udp.portFailed", errno),
                               passed: false)
        }
        let port = boundAddress.sin_port // already network byte order

        // Send the payload to 10.7.0.1 on the same port. The tunnel swaps
        // source/destination, so the datagram is delivered back to us.
        var destination = sockaddr_in()
        destination.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        destination.sin_family = sa_family_t(AF_INET)
        destination.sin_port = port
        destination.sin_addr.s_addr = inet_addr(TunnelManager.deviceAddress)
        let sent = payload.withUnsafeBufferPointer { buffer in
            withUnsafePointer(to: &destination) { pointer in
                pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockaddrPointer in
                    sendto(fd, buffer.baseAddress, buffer.count, 0,
                           sockaddrPointer, socklen_t(MemoryLayout<sockaddr_in>.size))
                }
            }
        }
        guard sent == payload.count else {
            return CheckResult(title: title,
                               detail: L10n.format("check.udp.sendFailed", TunnelManager.deviceAddress, errno),
                               passed: false)
        }

        // Wait briefly for the datagram to come back.
        var pollDescriptor = pollfd(fd: fd, events: Int16(POLLIN), revents: 0)
        let pollResult = poll(&pollDescriptor, 1, 1500)
        guard pollResult > 0, pollDescriptor.revents & Int16(POLLIN) != 0 else {
            return CheckResult(title: title,
                               detail: L10n.text("check.udp.timeout"),
                               passed: false)
        }

        var received = [UInt8](repeating: 0, count: 256)
        let receivedCount = received.withUnsafeMutableBufferPointer { buffer in
            recv(fd, buffer.baseAddress, buffer.count, 0)
        }
        guard receivedCount > 0 else {
            return CheckResult(title: title,
                               detail: L10n.format("check.udp.receiveFailed", errno),
                               passed: false)
        }
        let matches = Array(received.prefix(receivedCount)) == payload
        return CheckResult(title: title,
                           detail: matches
                               ? L10n.format("check.udp.returned", TunnelManager.deviceAddress, Int(UInt16(bigEndian: port)))
                               : L10n.text("check.udp.mismatch"),
                           passed: matches)
    }
}
