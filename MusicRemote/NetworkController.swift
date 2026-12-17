import Foundation
import UIKit
import CoreImage
import CoreImage.CIFilterBuiltins
import Darwin

final class NetworkController {

    static let shared = NetworkController()

    private let context = CIContext()

    // Wi-FiのIPアドレスを取得

    func getIPAddress() -> String? {

        var address: String?
        var interfaces: UnsafeMutablePointer<ifaddrs>?

        guard getifaddrs(&interfaces) == 0 else {
            return nil
        }

        defer {
            freeifaddrs(interfaces)
        }

        var pointer = interfaces

        while let current = pointer {

            let interface = current.pointee

            defer {
                pointer = interface.ifa_next
            }

            guard let socketAddress = interface.ifa_addr else {
                continue
            }

            let family = socketAddress.pointee.sa_family

            guard family == UInt8(AF_INET) else {
                continue
            }

            let name = String(cString: interface.ifa_name)

            guard name == "en0" else {
                continue
            }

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

            if result == 0 {

                address = String(cString: hostname)

                break
            }
        }

        return address
    }

    // 接続URLを生成

    func getServerURL(port: Int = 8080) -> String? {

        guard let ip = getIPAddress() else {
            return nil
        }

        return "http://\(ip):\(port)"
    }

    // QRコードを生成

    func generateQRCode(
        from text: String
    ) -> UIImage? {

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

    // URLをクリップボードにコピー

    func copyURL(port: Int = 8080) {

        guard let url = getServerURL(port: port) else {
            return
        }

        UIPasteboard.general.string = url
    }
}
