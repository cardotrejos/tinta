import Foundation
import TintaKit
import TintaLAN

/// Optional adapters for users who still have the compatible vendor firmware.
/// No probing other network addresses. No automatic repeat of an uncertain write.
public enum Stock {
    public enum Receipt: Equatable {
        case displayed
        case savedAndRequested(String)
        case savedOnly(String)
    }

    private static func address(_ text: String) throws -> UInt32 {
        let parts = text.split(separator: ".", omittingEmptySubsequences: false).compactMap { UInt8($0) }
        guard parts.count == 4, parts.map(String.init).joined(separator: ".") == text,
              parts[0] == 10 || parts[0] == 127 ||
                (parts[0] == 172 && (16...31).contains(parts[1])) ||
                (parts[0] == 192 && parts[1] == 168) else {
            throw InkError.invalid("Enter an IPv4 address on your local network.")
        }
        return parts.reduce(UInt32(0)) { ($0 << 8) | UInt32($1) }
    }

    /// Always send the original PNG. Device::show_with_format handles dithering.
    public static func sendNote4(png: Data, gray: Bool, ip: String, port: UInt16 = 32342) async throws -> Receipt {
        let addr = try address(ip)
        let code = await Task.detached(priority: .userInitiated) {
            png.withUnsafeBytes { buf in
                tinta_note4_show(addr, port, gray ? 4 : 1, buf.bindMemory(to: UInt8.self).baseAddress, buf.count)
            }
        }.value
        switch code {
        case 0: return .displayed
        case 2: throw InkError.invalid("NOTE4 is busy. Close the other connection.")
        case 3: throw InkError.invalid("NOTE4 did not respond. Check its IP address and standby Wi-Fi.")
        case 4: throw InkError.invalid("This firmware does not support the local transfer format.")
        case 6: throw InkError.invalid("NOTE4 could not display the image.")
        case 7: throw InkError.invalid("Choose a valid PNG up to 8 MB.")
        default: throw InkError.invalid("Delivery unconfirmed. Check the display before sending again.")
        }
    }

    /// LazyYoun 2bp. Upload success means storage, not display completion.
    public static func sendNote4C(_ frame: Frame, ip: String, port: UInt16 = 80) async throws -> Receipt {
        _ = try address(ip)
        guard frame.panel == .note4C, port > 0 else { throw InkError.invalid("Expected a NOTE4C frame.") }
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 25
        config.timeoutIntervalForResource = 50
        config.httpShouldSetCookies = false
        let session = URLSession(configuration: config, delegate: LocalOnly(), delegateQueue: nil)
        defer { session.invalidateAndCancel() }
        func call(_ route: String, _ body: Data? = nil, json: Bool = false) async throws -> [String: Any] {
            guard let url = URL(string: "http://\(ip):\(port)\(route)") else { throw InkError.invalid("Invalid IP address.") }
            var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData)
            if let body {
                req.httpMethod = "POST"
                req.httpBody = body
                req.setValue(json ? "application/json" : "application/octet-stream", forHTTPHeaderField: "Content-Type")
            }
            let (data, response) = try await session.data(for: req)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200, data.count < 4096,
                  let reply = try JSONSerialization.jsonObject(with: data) as? [String: Any]
            else { throw InkError.invalid("Unexpected response from the gallery service.") }
            return reply
        }
        let status = try await call("/status")
        guard status["status"] as? String == "ready", status["ip"] as? String == ip,
              ["ap","lan"].contains(status["mode"] as? String ?? "") else {
            throw InkError.invalid("Check the NOTE4C IP address and enable the local gallery.")
        }
        let upload = try await call("/upload?format=bwry2bpp", Data(frame.bytes))
        guard upload["success"] as? Bool == true, let id = upload["id"] as? String,
              (1...15).contains(id.utf8.count) else {
            throw InkError.invalid("Save unconfirmed. Check the gallery.")
        }
        let request = try JSONSerialization.data(withJSONObject: ["id": id])
        let show = try? await call("/photo/show", request, json: true)
        return show?["success"] as? Bool == true ? .savedAndRequested(id) : .savedOnly(id)
    }
}

private final class LocalOnly: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}
