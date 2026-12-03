import Foundation

/// Entity record compatible with both GTA5-Mods Map Editor (`<Map>`) and Menyoo Spooner (`<SpoonerPlacements>`) XML files.
struct MapEntityItem {
    enum Kind: Int32 {
        case prop = 0
        case vehicle = 1
        case ped = 2
    }

    var kind: Kind = .prop
    var modelName: String = ""
    var modelHash: UInt32 = 0
    var x: Float = 0
    var y: Float = 0
    var z: Float = 0
    var rx: Float = 0
    var ry: Float = 0
    var rz: Float = 0
    var qx: Float = 0
    var qy: Float = 0
    var qz: Float = 0
    var qw: Float = 1
    var useQuaternion: Bool = false
    var frozen: Bool = true
    var dynamic: Bool = false
    var hasCollision: Bool = true
    var visible: Bool = true
    var invincible: Bool = false
    var primaryColor: Int32 = -1
    var secondaryColor: Int32 = -1
    var weaponHash: UInt32 = 0
    var lodDist: Int32 = 0

    func toCSpec() -> PGMapEntitySpec {
        PGMapEntitySpec(
            kind: kind.rawValue,
            modelHash: modelHash,
            x: x, y: y, z: z,
            rx: rx, ry: ry, rz: rz,
            qx: qx, qy: qy, qz: qz, qw: qw,
            useQuaternion: useQuaternion,
            frozen: frozen,
            dynamic: dynamic,
            hasCollision: hasCollision,
            visible: visible,
            invincible: invincible,
            primaryColor: primaryColor,
            secondaryColor: secondaryColor,
            weaponHash: weaponHash,
            lodDist: lodDist
        )
    }
}

struct ParsedMapDocument {
    let url: URL
    let name: String
    let isEnabled: Bool
    let formatName: String
    let items: [MapEntityItem]

    var propCount: Int { items.filter { $0.kind == .prop }.count }
    var vehicleCount: Int { items.filter { $0.kind == .vehicle }.count }
    var pedCount: Int { items.filter { $0.kind == .ped }.count }

    var teleportTarget: (x: Float, y: Float, z: Float)? {
        guard let first = items.first else { return nil }
        return (first.x, first.y, first.z)
    }
}

/// Parses GTA V Map Editor (`.xml`) and Menyoo Spooner (`.xml`) files, plus manages saved/installed maps in `mods/maps`.
enum MapXMLStore {
    private static let autoLoadKey = "subinMapEditorAutoLoadRelPath"
    private static let loadedMapKey = "subinMapEditorLoadedName"

    static var mapsDirectory: URL {
        let url = ModManagerViewController.modsDirectory.appendingPathComponent("maps")
        if !FileManager.default.fileExists(atPath: url.path) {
            try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        }
        return url
    }

    static var autoLoadRelativePath: String? {
        get { UserDefaults.standard.string(forKey: autoLoadKey) }
        set { UserDefaults.standard.set(newValue, forKey: autoLoadKey) }
    }

    static var activeMapName: String? {
        get { UserDefaults.standard.string(forKey: loadedMapKey) }
        set { UserDefaults.standard.set(newValue, forKey: loadedMapKey) }
    }

    static func joaat(_ key: String) -> UInt32 {
        key.withCString { PGJoaatHash($0) }
    }

    static func parseHash(_ raw: String) -> UInt32? {
        let s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty else { return nil }
        if s.lowercased().hasPrefix("0x") {
            return UInt32(s.dropFirst(2), radix: 16)
        }
        if let signed = Int64(s) {
            return UInt32(truncatingIfNeeded: signed)
        }
        return joaat(s)
    }

    static func isSupportedMapXML(at url: URL) -> Bool {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return false }
        defer { try? handle.close() }
        let head = (try? handle.read(upToCount: 65536)) ?? Data()
        let encodings: [String.Encoding] = [.utf8, .utf16, .utf16LittleEndian, .utf16BigEndian]
        for enc in encodings {
            if let decoded = String(data: head, encoding: enc) {
                let text = decoded.lowercased()
                if text.contains("<mapobject") || text.contains("<spoonerplacements") || (text.contains("<map") && text.contains("<objects")) {
                    return true
                }
            }
        }
        let lossy = String(decoding: head, as: UTF8.self).lowercased()
        return lossy.contains("<mapobject") || lossy.contains("<spoonerplacements") || (lossy.contains("<map") && lossy.contains("<objects"))
    }

    /// Scans `Documents/mods` (prioritizing `mods/maps`) for enabled or `.disabled` Map Editor / Menyoo `.xml` files.
    static func scanMaps(in modsDir: URL = ModManagerViewController.modsDirectory) -> [ParsedMapDocument] {
        _ = mapsDirectory
        let fm = FileManager.default
        guard let enumerator = fm.enumerator(
            at: modsDir,
            includingPropertiesForKeys: [.isRegularFileKey, .contentModificationDateKey],
            options: [.skipsHiddenFiles]
        ) else { return [] }

        var results: [ParsedMapDocument] = []
        var seen = Set<String>()
        for case let url as URL in enumerator {
            guard (try? url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true else { continue }
            let ext = url.pathExtension.lowercased()
            let enabled = ext != "disabled"
            let effectiveURL = enabled ? url : url.deletingPathExtension()
            guard effectiveURL.pathExtension.lowercased() == "xml" else { continue }
            let lowerName = effectiveURL.lastPathComponent.lowercased()
            if ["dlclist.xml", "gameconfig.xml", "setup2.xml", "content.xml", "assembly.xml", "pausemenu.xml", "frontend.xml"].contains(lowerName) {
                continue
            }
            guard isSupportedMapXML(at: url) else { continue }
            let std = url.standardizedFileURL.path
            guard seen.insert(std).inserted else { continue }
            if let doc = parse(url: url, isEnabled: enabled) {
                results.append(doc)
            }
        }
        return results.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    static func relativePath(of url: URL, under modsDir: URL = ModManagerViewController.modsDirectory) -> String {
        let base = modsDir.standardizedFileURL.pathComponents
        let full = url.standardizedFileURL.pathComponents
        if full.count > base.count, Array(full.prefix(base.count)) == base {
            return full.dropFirst(base.count).joined(separator: "/")
        }
        return url.lastPathComponent
    }

    static func parse(url: URL, isEnabled: Bool? = nil) -> ParsedMapDocument? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        let delegate = MapXMLDelegate()
        let parser = XMLParser(data: data)
        parser.shouldResolveExternalEntities = false
        parser.delegate = delegate
        guard parser.parse() else { return nil }
        let enabled = isEnabled ?? (url.pathExtension.lowercased() != "disabled")
        let baseName = (enabled ? url : url.deletingPathExtension()).deletingPathExtension().lastPathComponent
        return ParsedMapDocument(
            url: url,
            name: baseName,
            isEnabled: enabled,
            formatName: delegate.formatName,
            items: delegate.items
        )
    }

    static func loadIntoEngine(_ doc: ParsedMapDocument, teleportOnFinish: Bool = false) -> Bool {
        guard !doc.items.isEmpty else { return false }
        let specs = doc.items.map { $0.toCSpec() }
        let ok = doc.name.withCString { PGMapLoadBegin($0, Int32(specs.count)) }
        guard ok else { return false }
        let chunkSize = 256
        var offset = 0
        while offset < specs.count {
            let end = min(offset + chunkSize, specs.count)
            let slice = Array(specs[offset..<end])
            _ = slice.withUnsafeBufferPointer { ptr in
                PGMapLoadAppend(ptr.baseAddress, Int32(slice.count))
            }
            offset = end
        }
        if teleportOnFinish, let tp = doc.teleportTarget {
            PGMapSetTeleportOnFinish(tp.x, tp.y, tp.z)
        }
        PGMapLoadCommit()
        activeMapName = doc.name
        return true
    }

    static func unloadFromEngine() {
        PGMapUnloadAll()
        activeMapName = nil
    }

    static func saveMapXML(named rawName: String, items: [MapEntityItem]) throws -> URL {
        let cleaned = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "\\", with: "_")
        let finalName = cleaned.isEmpty ? "SUBIN_CustomMap" : cleaned
        var xml = "<?xml version=\"1.0\" encoding=\"utf-8\"?>\n<Map>\n  <Objects>\n"
        for item in items {
            let typeStr = item.kind == .vehicle ? "Vehicle" : (item.kind == .ped ? "Ped" : "Prop")
            let signedHash = Int32(bitPattern: item.modelHash)
            xml += """
                <MapObject>
                  <Type>\(typeStr)</Type>
                  <Position>
                    <X>\(String(format: "%.4f", item.x))</X>
                    <Y>\(String(format: "%.4f", item.y))</Y>
                    <Z>\(String(format: "%.4f", item.z))</Z>
                  </Position>
                  <Rotation>
                    <X>\(String(format: "%.4f", item.rx))</X>
                    <Y>\(String(format: "%.4f", item.ry))</Y>
                    <Z>\(String(format: "%.4f", item.rz))</Z>
                  </Rotation>
                  <Hash>\(signedHash)</Hash>
                  <Dynamic>\(item.dynamic ? "true" : "false")</Dynamic>
                  <FrozenPos>\(item.frozen ? "true" : "false")</FrozenPos>
                  <HasCollision>\(item.hasCollision ? "true" : "false")</HasCollision>
                </MapObject>\n
            """
        }
        xml += "  </Objects>\n</Map>\n"
        let dest = mapsDirectory.appendingPathComponent(finalName + ".xml")
        try Data(xml.utf8).write(to: dest, options: .atomic)
        return dest
    }
}

private final class MapXMLDelegate: NSObject, XMLParserDelegate {
    var items: [MapEntityItem] = []
    var formatName = "Map Editor XML"

    private var stack: [String] = []
    private var text = ""
    private var currentItem: MapEntityItem?
    private var inMapObject = false
    private var inPlacement = false

    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName: String?, attributes: [String: String]) {
        let lower = elementName.lowercased()
        stack.append(lower)
        text = ""
        if lower == "spoonerplacements" {
            formatName = "Menyoo Spooner XML"
        } else if lower == "mapobject" {
            inMapObject = true
            currentItem = MapEntityItem()
        } else if lower == "placement" && stack.contains("spoonerplacements") {
            inPlacement = true
            currentItem = MapEntityItem()
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        text += string
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName: String?) {
        let lower = elementName.lowercased()
        let val = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let parent = stack.count >= 2 ? stack[stack.count - 2] : ""

        if var item = currentItem, (inMapObject || inPlacement) {
            switch lower {
            case "type":
                let t = val.lowercased()
                if t == "vehicle" || t == "2" { item.kind = .vehicle; item.frozen = false; item.dynamic = true }
                else if t == "ped" || t == "1" { item.kind = .ped; item.frozen = false; item.dynamic = true }
                else { item.kind = .prop }
            case "hash", "modelhash":
                if let h = MapXMLStore.parseHash(val) { item.modelHash = h }
            case "model", "hashname":
                if !val.isEmpty {
                    item.modelName = val
                    if item.modelHash == 0 { item.modelHash = MapXMLStore.joaat(val) }
                }
            case "x":
                if let f = Float(val) {
                    if parent == "position" || parent == "positionrotation" { item.x = f }
                    else if parent == "rotation" { item.rx = f }
                    else if parent == "quaternion" { item.qx = f; item.useQuaternion = true }
                }
            case "y":
                if let f = Float(val) {
                    if parent == "position" || parent == "positionrotation" { item.y = f }
                    else if parent == "rotation" { item.ry = f }
                    else if parent == "quaternion" { item.qy = f; item.useQuaternion = true }
                }
            case "z":
                if let f = Float(val) {
                    if parent == "position" || parent == "positionrotation" { item.z = f }
                    else if parent == "rotation" { item.rz = f }
                    else if parent == "quaternion" { item.qz = f; item.useQuaternion = true }
                }
            case "w":
                if let f = Float(val), parent == "quaternion" { item.qw = f; item.useQuaternion = true }
            case "pitch":
                if let f = Float(val), parent == "positionrotation" { item.rx = f }
            case "roll":
                if let f = Float(val), parent == "positionrotation" { item.ry = f }
            case "yaw":
                if let f = Float(val), parent == "positionrotation" { item.rz = f }
            case "frozenpos", "freezepos", "isfrozen":
                item.frozen = val.lowercased() == "true" || val == "1"
            case "dynamic":
                item.dynamic = val.lowercased() == "true" || val == "1"
            case "hascollision":
                item.hasCollision = val.lowercased() == "true" || val == "1"
            case "isvisible":
                item.visible = val.lowercased() == "true" || val == "1"
            case "isinvincible":
                item.invincible = val.lowercased() == "true" || val == "1"
            case "primarycolor", "primary":
                if let c = Int32(val) { item.primaryColor = c }
            case "secondarycolor", "secondary":
                if let c = Int32(val) { item.secondaryColor = c }
            case "weapon":
                if let h = MapXMLStore.parseHash(val) { item.weaponHash = h }
            case "loddistance":
                if let l = Int32(val) { item.lodDist = l }
            default:
                break
            }
            currentItem = item
        }

        if (lower == "mapobject" && inMapObject) || (lower == "placement" && inPlacement) {
            if let item = currentItem, item.modelHash != 0 {
                items.append(item)
            }
            currentItem = nil
            inMapObject = false
            inPlacement = false
        }
        if !stack.isEmpty { stack.removeLast() }
        text = ""
    }
}
