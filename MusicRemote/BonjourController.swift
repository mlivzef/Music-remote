import Foundation

final class BonjourController: NSObject, NetServiceDelegate {
    static let shared = BonjourController()
    private var service: NetService?
    private(set) var isPublished = false
    private(set) var serviceName = ""
    private(set) var lastError: String?

    func start(port: Int32 = 8080) {
        stop()
        lastError = nil
        let newService = NetService(domain: "local.", type: "_musicremote._tcp.", name: "MusicRemote", port: port)
        newService.delegate = self
        let information: [String: Data] = [
            "version": Data(AppVersion.current.utf8),
            "device": Data("iPhone".utf8),
            "path": Data("/".utf8)
        ]
        newService.setTXTRecord(NetService.data(fromTXTRecord: information))
        service = newService
        newService.publish()
    }

    func stop() {
        service?.stop()
        service?.delegate = nil
        service = nil
        isPublished = false
        serviceName = ""
    }

    func netServiceDidPublish(_ sender: NetService) {
        isPublished = true
        serviceName = sender.name
        lastError = nil
        print("Bonjour published:", sender.name)
    }

    func netService(_ sender: NetService, didNotPublish errorDict: [String: NSNumber]) {
        isPublished = false
        lastError = "Bonjour公開失敗: \(errorDict)"
        print(lastError ?? "")
    }

    func netServiceDidStop(_ sender: NetService) {
        isPublished = false
    }
}
