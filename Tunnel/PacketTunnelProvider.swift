import Foundation
import NetworkExtension
import os

/// Local loopback packet tunnel.
///
/// Creates a virtual interface (10.7.1.1) and routes only 10.7.0.1/32 into
/// the tunnel. Every IPv4 packet that arrives has its source and destination
/// addresses swapped and is written straight back, so a connection opened to
/// 10.7.0.1 reaches this device's own services as if it came from another
/// machine on the network. All other traffic (including the internet) is
/// excluded and never enters the tunnel.
final class PacketTunnelProvider: NEPacketTunnelProvider {

    private let logger = Logger(subsystem: "com.manfath.app.tunnel", category: "PacketTunnel")
    private var isRunning = false

    override func startTunnel(options: [String: NSObject]?,
                              completionHandler: @escaping (Error?) -> Void) {
        let settings = NEPacketTunnelNetworkSettings(tunnelRemoteAddress: "10.7.0.1")

        let ipv4 = NEIPv4Settings(addresses: ["10.7.1.1"],
                                  subnetMasks: ["255.255.255.0"])
        // Only the device address itself goes through the tunnel.
        ipv4.includedRoutes = [
            NEIPv4Route(destinationAddress: "10.7.0.1", subnetMask: "255.255.255.255")
        ]
        // Everything else, including the default route, bypasses the tunnel.
        ipv4.excludedRoutes = [NEIPv4Route.default()]
        settings.ipv4Settings = ipv4
        settings.mtu = 1280

        setTunnelNetworkSettings(settings) { [weak self] error in
            guard let self else {
                completionHandler(error)
                return
            }
            if let error {
                self.logger.error("Failed to apply tunnel settings: \(error.localizedDescription, privacy: .public)")
                completionHandler(error)
                return
            }
            self.isRunning = true
            self.logger.info("Local tunnel started")
            self.readPacketLoop()
            completionHandler(nil)
        }
    }

    override func stopTunnel(with reason: NEProviderStopReason,
                             completionHandler: @escaping () -> Void) {
        isRunning = false
        logger.info("Local tunnel stopped, reason: \(reason.rawValue, privacy: .public)")
        completionHandler()
    }

    private func readPacketLoop() {
        packetFlow.readPackets { [weak self] packets, protocols in
            guard let self, self.isRunning else { return }

            var returnPackets: [Data] = []
            var returnProtocols: [NSNumber] = []
            returnPackets.reserveCapacity(packets.count)
            returnProtocols.reserveCapacity(packets.count)

            for (index, packet) in packets.enumerated() {
                guard protocols[index].int32Value == AF_INET,
                      let swapped = Self.swappingSourceAndDestination(packet) else {
                    continue
                }
                returnPackets.append(swapped)
                returnProtocols.append(protocols[index])
            }

            if !returnPackets.isEmpty {
                self.packetFlow.writePackets(returnPackets, withProtocols: returnProtocols)
            }
            self.readPacketLoop()
        }
    }

    /// Returns the IPv4 packet with source (bytes 12-15) and destination
    /// (bytes 16-19) addresses swapped, or nil for non-IPv4/short packets.
    /// Swapping the two addresses does not change the IP header checksum or
    /// the TCP/UDP pseudo-header checksum, so no fix-up is needed.
    private static func swappingSourceAndDestination(_ packet: Data) -> Data? {
        guard packet.count >= 20 else { return nil }
        var bytes = [UInt8](packet)
        guard bytes[0] >> 4 == 4 else { return nil }
        let source = Array(bytes[12..<16])
        let destination = Array(bytes[16..<20])
        bytes.replaceSubrange(12..<16, with: destination)
        bytes.replaceSubrange(16..<20, with: source)
        return Data(bytes)
    }
}
