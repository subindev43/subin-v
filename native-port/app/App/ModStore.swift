import Foundation
import CryptoKit

struct StoreMod: Decodable {
    let id: String
    let name: String
    let type: String
    let version: String
    let description: String
    let size: Int64
    let downloadURL: URL
    let sha256: String
    let folder: String
    let legacy: Bool
}

struct ModCatalog: Decodable {
    let version: Int
    let mods: [StoreMod]
}

enum ModStore {
    // Change this URL only if the catalog moves to another repository.
    static let catalogURL = URL(string: "https://raw.githubusercontent.com/subindev43/subin-v/lite/native-port/app/Resources/mod-catalog.json")!

    static func loadCatalog(completion: @escaping (Result<ModCatalog, Error>) -> Void) {
        URLSession.shared.dataTask(with: catalogURL) { data, _, error in
            if let error { DispatchQueue.main.async { completion(.failure(error)) }; return }
            guard let data else {
                DispatchQueue.main.async { completion(.failure(ModError("Không nhận được danh sách Mod Store."))) }
                return
            }
            do {
                let catalog = try JSONDecoder().decode(ModCatalog.self, from: data)
                DispatchQueue.main.async { completion(.success(catalog)) }
            } catch {
                DispatchQueue.main.async { completion(.failure(ModError("JSON Mod Store không hợp lệ: \(error.localizedDescription)"))) }
            }
        }.resume()
    }

    static func install(_ mod: StoreMod, into modsDirectory: URL, progress: @escaping (Double) -> Void, completion: @escaping (Result<Void, Error>) -> Void) {
        if mod.id.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == "int_lodge" {
            DispatchQueue.main.async {
                completion(.failure(ModError("Bayview Lodge đang tạm khóa vì crash Native trap 5 khi vào khu vực MLO. Gói chưa được cài để bảo vệ game.")))
            }
            return
        }
        let request = URLRequest(url: mod.downloadURL, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 60)
        URLSession.shared.downloadTask(with: request) { tempURL, response, error in
            do {
                if let error { throw error }
                guard let tempURL else { throw ModError("Tải Mod thất bại.") }
                if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
                    throw ModError("Máy chủ trả về HTTP \(http.statusCode).")
                }
                let data = try Data(contentsOf: tempURL)
                let digest = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
                guard digest.caseInsensitiveCompare(mod.sha256) == .orderedSame else {
                    throw ModError("SHA256 không khớp. Gói tải về có thể bị lỗi.")
                }
                let staging = FileManager.default.temporaryDirectory.appendingPathComponent("subin-store-" + UUID().uuidString)
                try FileManager.default.createDirectory(at: staging, withIntermediateDirectories: true)
                defer { try? FileManager.default.removeItem(at: staging) }
                let zip = staging.appendingPathComponent("mod.zip")
                try data.write(to: zip, options: .atomic)
                let extracted = gi_extract_archive(zip.path, staging.path)
                guard extracted > 0 else { throw ModError("Không thể giải nén gói Mod.") }
                let source = staging.appendingPathComponent(mod.folder)
                guard FileManager.default.fileExists(atPath: source.path) else {
                    throw ModError("Gói Mod thiếu thư mục \(mod.folder).")
                }
                let destination = modsDirectory.appendingPathComponent(mod.folder)
                try? FileManager.default.removeItem(at: destination)
                try FileManager.default.copyItem(at: source, to: destination)
                DispatchQueue.main.async { completion(.success(())) }
            } catch {
                DispatchQueue.main.async { completion(.failure(error)) }
            }
        }.resume()
    }
}
