import Foundation
import Compression
#if canImport(FoundationXML)
import FoundationXML
#endif

struct ModError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
    init(_ message: String) { self.message = message }
}

/// Reads the open RPF7 table and XML metadata; geometry stays in the original archive.
/// Format reference: dexyfex/CodeWalker, RpfFile.cs (binary/resource entry layouts).
struct RPFArchive {
    struct Entry {
        let path: String
        let offset: Int
        let size: Int
        let unpacked: Int
        let encrypted: Bool
        let compressed: Bool
        let resourceVersion: Int?
    }
    let bytes: Data
    let entries: [Entry]

    init(url: URL) throws { try self.init(bytes: Data(contentsOf: url, options: .mappedIfSafe)) }
    init(bytes: Data) throws {
        self.bytes = bytes
        func word(_ at: Int) throws -> UInt32 {
            guard at >= 0, at <= bytes.count - 4 else { throw ModError("RPF bị thiếu dữ liệu.") }
            return bytes[at..<(at + 4)].enumerated().reduce(UInt32(0)) { $0 | UInt32($1.element) << (8 * $1.offset) }
        }
        guard try word(0) == 0x52504637 else { throw ModError("Tệp không phải gói RPF7 của GTA V Legacy.") }
        let count = Int(try word(4)), namesSize = Int(try word(8))
        guard count > 0, count <= 100_000, namesSize > 0, namesSize <= 8 * 1024 * 1024,
              16 + count * 16 + namesSize <= bytes.count else { throw ModError("Bảng tệp RPF bị hỏng.") }
        guard try word(12) == 0x4e45504f else { throw ModError("Bảng RPF đã mã hóa. Hãy xuất gói mở bằng OpenIV trước khi nhập.") }
        let namesStart = 16 + count * 16
        func name(_ offset: Int) throws -> String {
            guard offset >= 0, offset < namesSize else { throw ModError("Tên tệp RPF không hợp lệ.") }
            let tail = bytes[(namesStart + offset)..<(namesStart + namesSize)]
            guard let zero = tail.firstIndex(of: 0), let text = String(data: bytes[(namesStart + offset)..<zero], encoding: .utf8),
                  text.utf8.count <= 255, !text.contains("/"), !text.contains("\\"), text != ".", text != ".." else { throw ModError("Đường dẫn trong RPF không hợp lệ.") }
            return text.lowercased()
        }
        var output: [Entry] = [], visited = Set<Int>()
        func walk(_ index: Int, parent: String, depth: Int) throws {
            guard depth < 32, index >= 0, index < count, visited.insert(index).inserted else { throw ModError("Cấu trúc thư mục RPF bị hỏng hoặc lặp.") }
            let at = 16 + index * 16, first = try word(at), second = try word(at + 4)
            let directory = second == 0x7fffff00
            let text = try name(Int(directory ? first : first & 0xffff))
            guard index == 0 || !text.isEmpty else { throw ModError("Tệp RPF thiếu tên.") }
            let path = parent.isEmpty ? text : parent + "/" + text
            if directory {
                let start = Int(try word(at + 8)), length = Int(try word(at + 12))
                guard start <= count, length <= count - start else { throw ModError("Thư mục RPF vượt giới hạn.") }
                for child in start..<(start + length) { try walk(child, parent: path, depth: depth + 1) }
            } else {
                let resource = second & 0x80000000 != 0
                let packed = UInt64(first) | UInt64(second) << 32
                var size = Int(packed >> 16 & 0xffffff)
                let compressed = size != 0
                let offset = Int(packed >> 40 & (resource ? 0x7fffff : 0xffffff)) * 512
                let unpacked = Int(try word(at + 8)), flags = try word(at + 12)
                if resource && size == 0xffffff {
                    guard offset <= bytes.count - 16 else { throw ModError("Tài nguyên RPF bị cắt.") }
                    size = Int(bytes[offset + 7]) | Int(bytes[offset + 14]) << 8 | Int(bytes[offset + 5]) << 16 | Int(bytes[offset + 2]) << 24
                }
                if !resource && size == 0 { size = unpacked }
                guard offset >= namesStart + namesSize, size >= 0, offset <= bytes.count, size <= bytes.count - offset else { throw ModError("Dữ liệu tệp RPF vượt giới hạn.") }
                output.append(Entry(path: path, offset: offset, size: size, unpacked: unpacked,
                                    encrypted: !resource && flags != 0, compressed: compressed,
                                    resourceVersion: resource ? Int(((UInt32(unpacked) >> 28) << 4) | (flags >> 28)) : nil))
            }
        }
        try walk(0, parent: "", depth: 0)
        guard visited.count == count, Set(output.map(\.path)).count == output.count else { throw ModError("Bảng RPF chứa mục mồ côi hoặc trùng tên.") }
        entries = output
    }

    func metadata(_ entry: Entry) throws -> Data {
        guard entry.resourceVersion == nil, !entry.encrypted, entry.unpacked > 0,
              entry.unpacked <= 8 * 1024 * 1024 else { throw ModError("Metadata mod mã hóa hoặc quá lớn: \(entry.path)") }
        let data = bytes.subdata(in: entry.offset..<(entry.offset + entry.size))
        if !entry.compressed { return data }
        var result = Data(count: entry.unpacked)
        let valid = result.withUnsafeMutableBytes { out in data.withUnsafeBytes { input in
            gi_inflate_raw(input.baseAddress, UInt32(data.count), out.baseAddress, UInt32(entry.unpacked))
        } }
        guard valid == 1 else { throw ModError("Không giải nén được metadata: \(entry.path)") }
        return result
    }

    func nested(_ entry: Entry) throws -> RPFArchive {
        guard !entry.encrypted, entry.resourceVersion == nil else { throw ModError("RPF lồng đã mã hóa: \(entry.path)") }
        let raw = bytes.subdata(in: entry.offset..<(entry.offset + entry.size))
        if !entry.compressed { return try RPFArchive(bytes: raw) }
        guard entry.unpacked > 0, entry.unpacked <= 256 * 1024 * 1024 else { throw ModError("RPF lồng nén quá lớn: \(entry.path)") }
        var unpacked = Data(count: entry.unpacked)
        let valid = unpacked.withUnsafeMutableBytes { out in raw.withUnsafeBytes { input in
            gi_inflate_raw(input.baseAddress, UInt32(raw.count), out.baseAddress, UInt32(entry.unpacked))
        } }
        guard valid == 1 else { throw ModError("Không giải nén được RPF lồng: \(entry.path)") }
        return try RPFArchive(bytes: unpacked)
    }
}

final class ModXML: NSObject, XMLParserDelegate {
    private var current = "", text = ""
    private(set) var values: [String: [String]] = [:]
    static func read(_ data: Data) throws -> ModXML {
        let delegate = ModXML(), parser = XMLParser(data: data)
        parser.shouldResolveExternalEntities = false; parser.delegate = delegate
        guard parser.parse() else { throw ModError("XML của mod không hợp lệ.") }
        return delegate
    }
    func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?, attributes: [String: String]) { current = name; text = "" }
    func parser(_ parser: XMLParser, foundCharacters string: String) { text += string }
    func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
        if name == current { let value = text.trimmingCharacters(in: .whitespacesAndNewlines); if !value.isEmpty { values[name, default: []].append(value) } }
        current = ""; text = ""
    }
}

struct ModPack {
    let name: String
    let url: URL
    /// Every name the pack defines (vehicles, peds, texture and model files): used to detect clashes.
    let models: [String]
    /// Only the <modelName> entries of its vehicles.meta: the names that can be spawned as vehicles.
    let vehicleModels: [String]
    /// Only the <Name> / <ModelName> entries of its peds.meta: add-on ped skins.
    let pedModels: [String]
    let archive: RPFArchive
    let setup2Entry: RPFArchive.Entry
    let contentEntry: RPFArchive.Entry
    static func validName(_ name: String) -> Bool {
        !name.isEmpty && name.utf8.count <= 63 && name.utf8.allSatisfy { (97...122).contains($0) || (48...57).contains($0) || $0 == 95 || $0 == 45 }
    }
    init(url: URL, validateResources: Bool = true) throws {
        let archive = try RPFArchive(url: url)
        guard let setup = archive.entries.first(where: { $0.path == "setup2.xml" }) ?? archive.entries.first(where: { $0.path.hasSuffix("/setup2.xml") }),
              let content = archive.entries.first(where: { $0.path == "content.xml" }) ?? archive.entries.first(where: { $0.path.hasSuffix("/content.xml") }) else {
            throw ModError("Gói DLC thiếu setup2.xml hoặc content.xml.")
        }
        let xml = try ModXML.read(archive.metadata(setup))
        let rawDevice = (xml.values["deviceName"]?.first ?? xml.values["nameHash"]?.first ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let strippedDevice = rawDevice.hasPrefix("dlc_") ? String(rawDevice.dropFirst(4)) : rawDevice
        let fallbackName = url.deletingLastPathComponent().lastPathComponent.lowercased()
        let resolvedName = Self.validName(strippedDevice) ? strippedDevice : (Self.validName(fallbackName) ? fallbackName : "")
        guard !resolvedName.isEmpty else { throw ModError("Gói DLC không có deviceName hợp lệ.") }
        name = resolvedName; self.url = url; self.archive = archive
        self.setup2Entry = setup; self.contentEntry = content
        var models = Set<String>()
        for entry in archive.entries where entry.path.hasSuffix("vehicles.meta") {
            for model in (try? ModXML.read(archive.metadata(entry)).values["modelName"]) ?? [] {
                let model = model.lowercased()
                if Self.validName(model) { models.insert(model) }
            }
        }
        if models.isEmpty {
            for rpf in archive.entries where rpf.path.hasSuffix(".rpf") {
                guard let sub = try? archive.nested(rpf) else { continue }
                for entry in sub.entries where entry.path.hasSuffix("vehicles.meta") {
                    for model in (try? ModXML.read(sub.metadata(entry)).values["modelName"]) ?? [] {
                        let model = model.lowercased()
                        if Self.validName(model) { models.insert(model) }
                    }
                }
            }
        }
        // Texture dictionaries (…_mods, vehshare…) and ped names are not vehicles: listing them in the
        // spawner made most "Xe Mod" rows fail while NPCs drove the real model.
        self.vehicleModels = models.sorted()
        var pedSet = Set<String>()
        let extractPedNames: (ModXML?) -> [String] = { meta in
            guard let meta else { return [] }
            var out: [String] = []
            for (k, vals) in meta.values {
                let lk = k.lowercased()
                if lk == "modelname" || lk == "name" {
                    out.append(contentsOf: vals)
                }
            }
            return out
        }
        for entry in archive.entries where entry.path.hasSuffix("peds.meta") {
            let meta = try? ModXML.read(archive.metadata(entry))
            for model in extractPedNames(meta) {
                let model = model.lowercased()
                if Self.validName(model) {
                    pedSet.insert(model)
                    models.insert(model)
                }
            }
        }
        if pedSet.isEmpty {
            for rpf in archive.entries where rpf.path.hasSuffix(".rpf") {
                guard let sub = try? archive.nested(rpf) else { continue }
                for entry in sub.entries where entry.path.hasSuffix("peds.meta") {
                    let meta = try? ModXML.read(sub.metadata(entry))
                    for model in extractPedNames(meta) {
                        let model = model.lowercased()
                        if Self.validName(model) {
                            pedSet.insert(model)
                            models.insert(model)
                        }
                    }
                }
            }
        }
        // Fallback: if peds.meta is absent/encrypted, infer ped model names from ped*.rpf (.ymt / .yft / .ydd).
        if pedSet.isEmpty {
            let componentPrefixes = ["head_", "uppr_", "lowr_", "hand_", "feet_", "accs_", "teef_", "jbib_", "hair_", "berd_", "decl_", "task_", "suit_", "p_head_", "p_eyes_", "p_ears_"]
            for rpf in archive.entries where rpf.path.hasSuffix(".rpf") && rpf.path.lowercased().contains("ped") {
                guard let sub = try? archive.nested(rpf) else { continue }
                for res in sub.entries {
                    let lower = res.path.lowercased()
                    guard lower.hasSuffix(".ymt") || lower.hasSuffix(".yft") || lower.hasSuffix(".ydd") else { continue }
                    let base = (lower as NSString).lastPathComponent.components(separatedBy: ".").first ?? ""
                    guard !base.isEmpty, Self.validName(base), !base.hasSuffix("_hi"), !base.hasSuffix("_p"),
                          !componentPrefixes.contains(where: { base.hasPrefix($0) }) else { continue }
                    pedSet.insert(base)
                    models.insert(base)
                }
            }
        }
        self.pedModels = pedSet.sorted()
        var hasNonModelAssets = !models.isEmpty
        if validateResources {
            for entry in archive.entries where entry.path.hasSuffix(".rpf") {
                guard let nested = try? archive.nested(entry) else { continue }
                for resource in nested.entries {
                    if resource.path.hasSuffix(".yft") || resource.path.hasSuffix(".ytd") || resource.path.hasSuffix(".ydd") {
                        let expected = resource.path.hasSuffix(".yft") ? 162 : resource.path.hasSuffix(".ytd") ? 13 : 165
                        guard resource.resourceVersion == expected else { throw ModError("Gói \(name) dùng tài nguyên Enhanced không tương thích. Hãy dùng bản Legacy.") }
                        let base = (resource.path as NSString).lastPathComponent.components(separatedBy: ".").first?.lowercased() ?? ""
                        if !base.isEmpty && Self.validName(base) && !base.hasSuffix("_hi") {
                            models.insert(base)
                        }
                    } else if resource.path.hasSuffix(".ymap") || resource.path.hasSuffix(".ytyp") || resource.path.hasSuffix(".ydr") || resource.path.hasSuffix(".ybn") || resource.path.hasSuffix(".ycd") || resource.path.hasSuffix(".ypt") || resource.path.hasSuffix(".meta") || resource.path.hasSuffix(".xml") {
                        hasNonModelAssets = true
                    }
                }
            }
        }
        guard !models.isEmpty || hasNonModelAssets || !archive.entries.isEmpty else { throw ModError("DLC chưa có dữ liệu mod hợp lệ.") }
        self.models = models.sorted()
    }
}

/// Builds an unencrypted RPF7 ('OPEN' / 0x4e45504f) archive from flat or nested directory trees.
enum RPF7Writer {
    struct FileInput {
        let path: String // e.g. "peds.rpf", "common/data/peds.meta", "bianca_ada.ydd"
        let data: Data
    }

    private final class DirNode {
        let name: String
        var dirs: [String: DirNode] = [:]
        var files: [(name: String, data: Data)] = []
        var tocIndex: Int = 0
        var nameOffset: Int = 0
        init(name: String) { self.name = name }
    }

    static func rawDeflate(_ data: Data) -> Data? {
        guard !data.isEmpty else { return Data() }
        let cap = max(data.count + 65536, 4096)
        var out = Data(count: cap)
        let written: Int = out.withUnsafeMutableBytes { dstBuf in
            data.withUnsafeBytes { srcBuf in
                guard let dst = dstBuf.bindMemory(to: UInt8.self).baseAddress,
                      let src = srcBuf.bindMemory(to: UInt8.self).baseAddress else { return 0 }
                return compression_encode_buffer(dst, cap, src, data.count, nil, COMPRESSION_ZLIB)
            }
        }
        guard written > 0 else { return nil }
        out.count = written
        return out
    }

    static func build(files: [FileInput]) throws -> Data {
        let root = DirNode(name: "")
        for f in files {
            let parts = f.path.split(separator: "/").map { String($0).lowercased() }
            guard let fileName = parts.last, !fileName.isEmpty else { continue }
            var cur = root
            for dirPart in parts.dropLast() {
                if let existing = cur.dirs[dirPart] {
                    cur = existing
                } else {
                    let node = DirNode(name: dirPart)
                    cur.dirs[dirPart] = node
                    cur = node
                }
            }
            cur.files.append((fileName, f.data))
        }

        // Breadth-first flatten so each directory's children are contiguous in the TOC.
        enum FlatEntry {
            case dir(DirNode, startChild: Int, childCount: Int)
            case file(name: String, data: Data, nameOffset: Int)
        }

        var flat: [FlatEntry] = []
        var names = Data([0])

        func addName(_ s: String) -> Int {
            let off = names.count
            names.append(contentsOf: s.utf8)
            names.append(0)
            return off
        }

        var queue: [DirNode] = [root]
        root.tocIndex = 0
        flat.append(.dir(root, startChild: 0, childCount: 0))

        var qIdx = 0
        while qIdx < queue.count {
            let dir = queue[qIdx]
            qIdx += 1
            let subDirs = dir.dirs.values.sorted { $0.name < $1.name }
            let subFiles = dir.files.sorted { $0.name < $1.name }
            let startChild = flat.count
            let childCount = subDirs.count + subFiles.count
            flat[dir.tocIndex] = .dir(dir, startChild: startChild, childCount: childCount)

            for d in subDirs {
                d.nameOffset = addName(d.name)
                d.tocIndex = flat.count
                flat.append(.dir(d, startChild: 0, childCount: 0))
                queue.append(d)
            }
            for f in subFiles {
                let no = addName(f.name)
                flat.append(.file(name: f.name, data: f.data, nameOffset: no))
            }
        }

        while names.count % 16 != 0 { names.append(0) }

        let entryCount = flat.count
        let headerSize = 16 + entryCount * 16 + names.count
        let dataStart = (headerSize + 511) & ~511

        var toc = Data()
        toc.reserveCapacity(entryCount * 16)
        var body = Data(count: dataStart - headerSize)
        var curOffset = dataStart

        func appendU32(_ buf: inout Data, _ v: UInt32) {
            var le = v.littleEndian
            withUnsafeBytes(of: &le) { buf.append(contentsOf: $0) }
        }

        for entry in flat {
            switch entry {
            case let .dir(node, startChild, childCount):
                appendU32(&toc, UInt32(node.nameOffset))
                appendU32(&toc, 0x7fffff00)
                appendU32(&toc, UInt32(startChild))
                appendU32(&toc, UInt32(childCount))
            case let .file(name, raw, nameOffset):
                let isRSC7 = raw.count >= 16 &&
                    raw[0] == 0x52 && raw[1] == 0x53 && raw[2] == 0x43 && raw[3] == 0x37
                let blockOff = curOffset / 512
                if isRSC7 {
                    let sysFlags = raw.subdata(in: 8..<12).withUnsafeBytes { $0.load(as: UInt32.self).littleEndian }
                    let gfxFlags = raw.subdata(in: 12..<16).withUnsafeBytes { $0.load(as: UInt32.self).littleEndian }
                    let payload = raw.subdata(in: 16..<raw.count)
                    guard let comp = rawDeflate(payload), comp.count < 0xffffff else {
                        throw ModError("Không thể nén tài nguyên RPF: \(name)")
                    }
                    let packed = UInt64(nameOffset & 0xffff) |
                        (UInt64(comp.count & 0xffffff) << 16) |
                        (UInt64(blockOff & 0x7fffff) << 40) |
                        (UInt64(1) << 63)
                    appendU32(&toc, UInt32(packed & 0xffffffff))
                    appendU32(&toc, UInt32(packed >> 32))
                    appendU32(&toc, sysFlags)
                    appendU32(&toc, gfxFlags)
                    body.append(comp)
                    let pad = (512 - (comp.count % 512)) % 512
                    if pad > 0 { body.append(Data(count: pad)) }
                    curOffset += comp.count + pad
                } else {
                    // Store binary entries uncompressed (size = 0) for instant zero-CPU reads.
                    let packed = UInt64(nameOffset & 0xffff) |
                        (UInt64(blockOff & 0xffffff) << 40)
                    appendU32(&toc, UInt32(packed & 0xffffffff))
                    appendU32(&toc, UInt32(packed >> 32))
                    appendU32(&toc, UInt32(raw.count))
                    appendU32(&toc, 0)
                    body.append(raw)
                    let pad = (512 - (raw.count % 512)) % 512
                    if pad > 0 { body.append(Data(count: pad)) }
                    curOffset += raw.count + pad
                }
            }
        }

        var result = Data()
        result.reserveCapacity(headerSize + body.count)
        appendU32(&result, 0x52504637) // RPF7
        appendU32(&result, UInt32(entryCount))
        appendU32(&result, UInt32(names.count))
        appendU32(&result, 0x4e45504f) // OPEN
        result.append(toc)
        result.append(names)
        result.append(body)
        return result
    }
}
