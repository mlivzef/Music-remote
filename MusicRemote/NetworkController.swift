import Foundation
import UIKit
import CoreImage
import CoreImage.CIFilterBuiltins
import Darwin

final class NetworkController {

    static let shared = NetworkController()

    private let context = CIContext()

    // ネットワーク情報

    private struct NetworkAddress {

        let name: String
        let address: String
    }

    // IPv4アドレス一覧を取得

    private func getNetworkAddresses() -> [NetworkAddress] {

        var addresses: [NetworkAddress] = []

        var interfaces: UnsafeMutablePointer<ifaddrs>?

        guard getifaddrs(&interfaces) == 0 else {
            return []
        }

        defer {
            freeifaddrs(interfaces)
        }

        var pointer = interfaces

        while let current = pointer {

            let interface = current.pointee

            pointer = interface.ifa_next

            guard let socketAddress = interface.ifa_addr else {
                continue
            }

            guard socketAddress.pointee.sa_family == UInt8(AF_INET) else {
                continue
            }

            let flags = Int32(interface.ifa_flags)

            guard (flags & IFF_UP) != 0 else {
                continue
            }

            guard (flags & IFF_LOOPBACK) == 0 else {
                continue
            }

            let name = String(cString: interface.ifa_name)

            var hostname = [CChar](
                repeating: 0,
                count: Int(NI_MAXHOST)
            )

            let result = getnameinfo(
                socketAddress,
                socklen_t(socketAddress.pointee.sa_len),
                &hostname,
                socklen_t(hostname.count),
                nil,
                0,
                NI_NUMERICHOST
            )

            guard result == 0 else {
                continue
            }

            let address = String(cString: hostname)

            addresses.append(
                NetworkAddress(
                    name: name,
                    address: address
                )
            )
        }

        return addresses
    }

    // 接続用IPアドレス取得

    func getIPAddress() -> String? {

        let addresses = getNetworkAddresses()

        // テザリング親機

        if let hotspot = addresses.first(where: {

            $0.address == "172.20.10.1" &&
            !$0.name.hasPrefix("pdp_ip") &&
            !$0.name.hasPrefix("utun")

        }) {

            return hotspot.address
        }

        // 通常のWi-Fi

        if let wifi = addresses.first(where: {

            $0.name == "en0" &&
            !$0.address.hasPrefix("169.254.") &&
            $0.address != "0.0.0.0"

        }) {

            return wifi.address
        }

        // テザリング用ブリッジ

        if let bridge = addresses.first(where: {

            $0.name.hasPrefix("bridge") &&
            isPrivateAddress($0.address)

        }) {

            return bridge.address
        }

        // その他のLANインターフェース

        if let local = addresses.first(where: {

            $0.name.hasPrefix("en") &&
            isPrivateAddress($0.address)

        }) {

            return local.address
        }

        return nil
    }

    // プライベートIPアドレス判定

    private func isPrivateAddress(_ address: String) -> Bool {

        let parts = address
            .split(separator: ".")
            .compactMap { Int($0) }

        guard parts.count == 4 else {
            return false
        }

        if parts[0] == 10 {
            return true
        }

        if parts[0] == 192 && parts[1] == 168 {
            return true
        }

        if parts[0] == 172 &&
            (16...31).contains(parts[1]) {

            return true
        }

        return false
    }

    // サーバーURL生成

    func getServerURL(port: Int = 8080) -> String? {

        guard let ip = getIPAddress() else {
            return nil
        }

        return "http://\(ip):\(port)"
    }

    // QRコード生成

    func generateQRCode(from text: String) -> UIImage? {

        let filter = CIFilter.qrCodeGenerator()

        filter.message = Data(text.utf8)

        filter.correctionLevel = "M"

        guard let output = filter.outputImage else {
            return nil
        }

        let scaledImage = output.transformed(
            by: CGAffineTransform(
                scaleX: 10,
                y: 10
            )
        )

        guard let cgImage = context.createCGImage(
            scaledImage,
            from: scaledImage.extent
        ) else {

            return nil
        }

        return UIImage(cgImage: cgImage)
    }

    // URLコピー

    func copyURL(port: Int = 8080) {

        guard let url = getServerURL(port: port) else {
            return
        }

        UIPasteboard.general.string = url
    }
}
