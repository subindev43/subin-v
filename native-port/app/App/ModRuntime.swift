import Foundation

enum ModRuntime {
    struct Catalog {
        var packs: [ModPack] = []
        var problems: [String] = []
        var looseCount: Int = 0
        var loosePaths: [String] = []
        var loosePedModels: [String] = []
        var models: [String] { packs.flatMap(\.models).sorted() }
        /// Spawnable vehicle model names (vehicles.meta), for the spawner lists.
        var vehicleModels: [String] { packs.flatMap(\.vehicleModels).sorted() }
        /// Add-on ped skin model names (peds.meta + loose ped files), for the player skin switcher.
        var pedModels: [String] { Array(Set(packs.flatMap(\.pedModels) + loosePedModels)).sorted() }
    }
    static func catalog(_ directory: URL, validateResources: Bool = true) -> Catalog {
        var result = Catalog(), names = Set<String>(), vehicleModels = Set<String>(), pedModels = Set<String>()
        let files = ModFiles.scan(directory).filter { $0.isEnabled && $0.url.pathExtension.lowercased() == "rpf" }.sorted { $0.name < $1.name }
        for file in files {
            do {
                let pack = try ModPack(url: file.url, validateResources: validateResources)
                guard names.insert(pack.name).inserted else {
                    result.problems.append(file.name + ": Trùng gói DLC \(pack.name). Chỉ bật một phiên bản của gói này.")
                    continue
                }
                let dupVehicles = vehicleModels.intersection(pack.vehicleModels)
                if !dupVehicles.isEmpty {
                    result.problems.append(file.name + ": Cảnh báo trùng model xe (\(dupVehicles.sorted().joined(separator: ", "))) — vẫn nạp gói.")
                }
                vehicleModels.formUnion(pack.vehicleModels)
                pedModels.formUnion(pack.pedModels)
                result.packs.append(pack)
            } catch let error as ModError {
                if file.url.lastPathComponent.lowercased() == "dlc.rpf" || error.message.contains("Enhanced") || error.message.contains("mã hóa") || error.message.contains("Trùng") {
                    result.problems.append(file.name + ": " + error.localizedDescription)
                }
            } catch {
                if file.url.lastPathComponent.lowercased() == "dlc.rpf" {
                    result.problems.append(file.name + ": " + error.localizedDescription)
                }
            }
        }
        let packURLs = Set(result.packs.map { $0.url.standardizedFileURL })
        let loosePeds = scanLoosePedSets(in: directory, excluding: packURLs, validateResources: validateResources)
        result.loosePedModels = loosePeds.sets.map(\.name)
        result.problems.append(contentsOf: loosePeds.warnings)
        return result
    }

    private struct LoosePedSet {
        let name: String
        let hasProps: Bool
        let files: [(archiveName: String, url: URL)]
    }

    private static func scanLoosePedSets(in directory: URL, excluding packURLs: Set<URL>, validateResources: Bool) -> (sets: [LoosePedSet], warnings: [String]) {
        let pedExts: Set<String> = ["ydd", "yft", "ymt", "ytd"]
        var grouped: [String: (hasProps: Bool, exts: Set<String>, files: [String: URL])] = [:]
        for entry in ModFiles.scan(directory) where entry.isEnabled {
            if packURLs.contains(entry.url.standardizedFileURL) { continue }
            let ext = entry.url.pathExtension.lowercased()
            guard pedExts.contains(ext) else { continue }
            let rawStem = entry.url.deletingPathExtension().lastPathComponent.lowercased()
            let isProp = rawStem.hasSuffix("_p") && rawStem.count > 2
            let stem = isProp ? String(rawStem.dropLast(2)) : rawStem
            guard ModPack.validName(stem) else { continue }
            var g = grouped[stem] ?? (false, [], [:])
            if isProp { g.hasProps = true }
            if !isProp { g.exts.insert(ext) }
            let archiveName = "\(rawStem).\(ext)"
            if g.files[archiveName] == nil { g.files[archiveName] = entry.url }
            grouped[stem] = g
        }
        var sets: [LoosePedSet] = []
        var warnings: [String] = []
        for (stem, g) in grouped.sorted(by: { $0.key < $1.key }) {
            // A loose ped skin needs .ydd + (.ytd or .ymt or .yft) so we don't misclassify standalone vehicle .yft/.ytd.
            guard g.exts.contains("ydd"), g.exts.contains("ytd") || g.exts.contains("ymt") || g.exts.contains("yft") else { continue }
            if validateResources {
                var legacyValid = true
                for (name, url) in g.files {
                    guard let fh = try? FileHandle(forReadingFrom: url) else { continue }
                    let hdr = fh.readData(ofLength: 8)
                    try? fh.close()
                    guard hdr.count == 8, hdr[0] == 0x52, hdr[1] == 0x53, hdr[2] == 0x43, hdr[3] == 0x37 else { continue }
                    let ver = Int(hdr[4]) | (Int(hdr[5]) << 8)
                    let ext = (name as NSString).pathExtension.lowercased()
                    let expected = ext == "ydd" ? 165 : ext == "yft" ? 162 : ext == "ytd" ? 13 : 2
                    if ver != expected {
                        warnings.append("\(name): dùng tài nguyên Enhanced (v\(ver)), hãy dùng bản Legacy.")
                        legacyValid = false
                        break
                    }
                }
                if !legacyValid { continue }
            }
            let fileList = g.files.sorted(by: { $0.key < $1.key }).map { (archiveName: $0.key, url: $0.value) }
            sets.append(LoosePedSet(name: stem, hasProps: g.hasProps, files: fileList))
        }
        return (sets, warnings)
    }

    private static func buildLoosePedDLC(sets: [LoosePedSet], into runtime: URL) throws -> ModPack? {
        guard !sets.isEmpty else { return nil }
        var pedInputs: [RPF7Writer.FileInput] = []
        var pedItemsXML = ""
        for set in sets {
            for f in set.files {
                let data = try Data(contentsOf: f.url, options: .mappedIfSafe)
                pedInputs.append(RPF7Writer.FileInput(path: f.archiveName, data: data))
            }
            let propsName = set.hasProps ? "\(set.name)_p" : "null"
            pedItemsXML += """
                <Item>
                  <Name>\(set.name)</Name>
                  <PropsName>\(propsName)</PropsName>
                  <ClipDictionaryName>move_m@generic</ClipDictionaryName>
                  <ExpressionDictionaryName>null</ExpressionDictionaryName>
                  <ExpressionName>null</ExpressionName>
                  <Pedtype>CIVMALE</Pedtype>
                  <MovementClipSet>move_m@generic</MovementClipSet>
                  <StrafeClipSet>move_ped_strafing</StrafeClipSet>
                  <MovementClipSets />
                  <InjuredStrafeClipSet>move_ped_strafing_injured</InjuredStrafeClipSet>
                  <FullBodyDamageClipSet>dam_ko</FullBodyDamageClipSet>
                  <AdditiveDamageClipSet>dam_ad</AdditiveDamageClipSet>
                  <DefaultGestureClipSet>ANIM_GROUP_GESTURE_M_GENERIC</DefaultGestureClipSet>
                  <FacialClipsetGroupName>facial_clipset_group_gen_male</FacialClipsetGroupName>
                  <DefaultVisemeClipSet>ANIM_GROUP_VISEMES_M_LO</DefaultVisemeClipSet>
                  <SidestepClipSet>CLIP_SET_ID_INVALID</SidestepClipSet>
                  <PoseMatcherName>Male</PoseMatcherName>
                  <PoseMatcherProneName>Male_prone</PoseMatcherProneName>
                  <GetupSetHash>NMBS_GENERIC_GETUPS</GetupSetHash>
                  <CreatureMetadataName>null</CreatureMetadataName>
                  <DecisionMakerName>DEFAULT</DecisionMakerName>
                  <MotionTaskDataSetName>STANDARD_PED</MotionTaskDataSetName>
                  <DefaultTaskDataSetName>STANDARD_PED</DefaultTaskDataSetName>
                  <PedCapsuleName>STANDARD_MALE</PedCapsuleName>
                  <PedLayoutName />
                  <PedComponentSetName />
                  <PedComponentClothName />
                  <PedIKSettingsName />
                  <TaskDataName />
                  <IsStreamedGfx value="false" />
                  <AmbulanceShouldRespondTo value="true" />
                  <CanRideBikeWithNoHelmet value="false" />
                  <CanSpawnInCar value="true" />
                  <IsHeadBlendPed value="false" />
                  <bOnlyBulkyItemVariations value="false" />
                  <RelationshipGroup>CIVMALE</RelationshipGroup>
                  <NavCapabilitiesName>STANDARD_PED</NavCapabilitiesName>
                  <PerceptionInfo>DEFAULT_PERCEPTION</PerceptionInfo>
                  <DefaultBrawlingStyle>BS_AI</DefaultBrawlingStyle>
                  <DefaultUnarmedWeapon>WEAPON_UNARMED</DefaultUnarmedWeapon>
                  <Personality>Streamed_Male</Personality>
                  <CombatInfo>DEFAULT</CombatInfo>
                  <VfxInfoName>VFXPEDINFO_HUMAN_GENERIC</VfxInfoName>
                  <AmbientClipsForFlee>FLEE</AmbientClipsForFlee>
                  <Radio1>RADIO_GENRE_POP</Radio1>
                  <Radio2>RADIO_GENRE_PUNK</Radio2>
                  <FUpOffset value="0.000000" />
                  <RUpOffset value="0.000000" />
                  <FFrontOffset value="0.000000" />
                  <RFrontOffset value="0.147000" />
                  <MinActivationImpulse value="20.000000" />
                  <Stubble value="0.000000" />
                  <HDDist value="3.000000" />
                  <TargetingThreatModifier value="1.000000" />
                  <KilledPerceptionRangeModifer value="-1.000000" />
                  <Sexiness />
                  <Age value="0" />
                  <MaxPassengersInCar value="0" />
                  <ExternallyDrivenDOFs />
                  <PedVoiceGroup>MALE_GENERIC_PVG</PedVoiceGroup>
                  <AnimalAudioObject />
                  <AbilityType>SAT_NONE</AbilityType>
                  <ThermalBehaviour>TB_WARM</ThermalBehaviour>
                  <SuperconductsElectricity value="false" />
                  <ChargeGoalParam>CGP_NONE</ChargeGoalParam>
                  <DefaultAmbientPedModel />
                  <ScenarioOverride />
                  <GroupName />
                  <MinTimeBeforeScenario value="0.000000" />
                  <MaxTimeBeforeScenario value="0.000000" />
                  <RagdollType value="0" />
                  <HasLowLodPhysics value="false" />
                  <ThermalScale value="1.000000" />
                </Item>\n
            """
        }
        let pedsRPF = try RPF7Writer.build(files: pedInputs)
        let pedsMeta = """
        <?xml version="1.0" encoding="UTF-8"?>
        <CPedModelInfo__InitDataList>
          <InitDatas>
        \(pedItemsXML)  </InitDatas>
        </CPedModelInfo__InitDataList>
        """
        let setup2XML = """
        <?xml version="1.0" encoding="UTF-8"?>
        <SSetupData>
          <deviceName>dlc_subinpeds</deviceName>
          <datFile>content.xml</datFile>
          <timeStamp>04/12/2026 12:00:00</timeStamp>
          <nameHash>subinpeds</nameHash>
          <contentChangeSetGroups>
            <Item>
              <NameHash>GROUP_STARTUP</NameHash>
              <ContentChangeSets>
                <Item>SUBINPEDS_AUTOGEN</Item>
              </ContentChangeSets>
            </Item>
          </contentChangeSetGroups>
          <startupScript />
          <scriptCallstackSize value="0" />
          <type>EXTRACONTENT_COMPAT_PACK</type>
          <order value="100" />
          <minorOrder value="0" />
          <isLevelPack value="false" />
          <dependencyPackHash />
          <requiredVersion />
          <subPackCount value="0" />
        </SSetupData>
        """
        let contentXML = """
        <?xml version="1.0" encoding="UTF-8"?>
        <CDataFileMgr__ContentsOfDataFileXml>
          <disabledFiles />
          <includedXmlFiles />
          <includedDataFiles />
          <dataFiles>
            <Item>
              <filename>dlc_subinpeds:/peds.rpf</filename>
              <fileType>RPF_FILE</fileType>
              <overlay value="false" />
              <disabled value="true" />
              <persistent value="true" />
            </Item>
            <Item>
              <filename>dlc_subinpeds:/common/data/peds.meta</filename>
              <fileType>PED_METADATA_FILE</fileType>
              <overlay value="false" />
              <disabled value="true" />
              <persistent value="false" />
            </Item>
          </dataFiles>
          <contentChangeSets>
            <Item>
              <changeSetName>SUBINPEDS_AUTOGEN</changeSetName>
              <filesToInvalidate />
              <filesToDisable />
              <filesToEnable>
                <Item>dlc_subinpeds:/peds.rpf</Item>
                <Item>dlc_subinpeds:/common/data/peds.meta</Item>
              </filesToEnable>
              <txdToLoad />
              <txdToUnload />
              <residentResources />
              <unregisterResources />
            </Item>
          </contentChangeSets>
          <patchFiles />
        </CDataFileMgr__ContentsOfDataFileXml>
        """
        let dlcData = try RPF7Writer.build(files: [
            RPF7Writer.FileInput(path: "setup2.xml", data: Data(setup2XML.utf8)),
            RPF7Writer.FileInput(path: "content.xml", data: Data(contentXML.utf8)),
            RPF7Writer.FileInput(path: "peds.rpf", data: pedsRPF),
            RPF7Writer.FileInput(path: "common/data/peds.meta", data: Data(pedsMeta.utf8))
        ])
        let dir = runtime.appendingPathComponent("subinpeds", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let dlcURL = dir.appendingPathComponent("dlc.rpf")
        try dlcData.write(to: dlcURL, options: .atomic)
        return try ModPack(url: dlcURL, validateResources: false)
    }

    /// Core engine files that must stay managed by the port; replacing them with PC versions causes crashes.
    private static let protectedManifestPaths: Set<String> = [
        "common/data/dlclist.xml",
        "common/data/gameconfig.xml"
    ]
    /// Never resolve critical engine/UI/archive names by basename alone; require explicit relative path.
    private static let unsafeBasenameTargets: Set<String> = [
        "dlc.rpf", "setup2.xml", "content.xml", "dlclist.xml", "gameconfig.xml",
        "pausemenu.xml", "frontend.xml", "vehicles.rpf", "weapons.rpf", "script.rpf"
    ]

    private static func manifestLookup(_ files: [[Any]]) -> (byLowerPath: [String: Int], uniqueBasename: [String: String]) {
        var byLowerPath: [String: Int] = [:]
        var basenamePaths: [String: [String]] = [:]
        byLowerPath.reserveCapacity(files.count)
        for (idx, entry) in files.enumerated() {
            guard let path = entry.first as? String else { continue }
            let lower = path.lowercased()
            byLowerPath[lower] = idx
            let base = (lower as NSString).lastPathComponent
            if !base.isEmpty { basenamePaths[base, default: []].append(path) }
        }
        var uniqueBasename: [String: String] = [:]
        for (base, list) in basenamePaths where list.count == 1 {
            if !unsafeBasenameTargets.contains(base) && !base.hasSuffix(".rpf") {
                uniqueBasename[base] = list[0]
            }
        }
        return (byLowerPath, uniqueBasename)
    }

    private static func validateLooseOverride(fileURL: URL, targetLower: String, validateRPF: Bool) -> String? {
        if protectedManifestPaths.contains(targetLower) {
            return "Bỏ qua tệp \(fileURL.lastPathComponent) vì \(targetLower) được SUBIN V quản lý tự động (dùng bản PC dễ gây crash)."
        }
        if validateRPF && fileURL.pathExtension.lowercased() == "rpf" {
            do {
                _ = try RPFArchive(url: fileURL)
            } catch {
                return "\(fileURL.lastPathComponent): \(error.localizedDescription) (đã bỏ qua để tránh crash khi vào game)."
            }
        }
        return nil
    }

    private static func resolveLooseOverrides(mods: URL, files: [[Any]], excluding packURLs: Set<URL>, validateRPF: Bool = true) -> (resolved: [(targetPath: String, fileURL: URL)], warnings: [String]) {
        let lookup = manifestLookup(files)
        var resolved: [(String, URL)] = []
        var warnings: [String] = []
        var seenTargets = Set<String>()
        for entry in ModFiles.scan(mods) where entry.isEnabled {
            if packURLs.contains(entry.url.standardizedFileURL) { continue }
            let lower = entry.name.lowercased()
            var targetLower: String?
            if lookup.byLowerPath[lower] != nil {
                targetLower = lower
            } else {
                // Strip leading wrapper folder(s), e.g. mods/MyMod/common/data/handling.meta -> common/data/handling.meta.
                let parts = lower.split(separator: "/")
                if parts.count > 1 {
                    for dropCount in 1..<parts.count {
                        let candidate = parts.dropFirst(dropCount).joined(separator: "/")
                        if lookup.byLowerPath[candidate] != nil {
                            targetLower = candidate
                            break
                        }
                    }
                }
                // Match unique manifest filenames placed flat under mods/, e.g. mods/handling.meta.
                if targetLower == nil, let base = parts.last.map(String.init), let unique = lookup.uniqueBasename[base] {
                    targetLower = unique.lowercased()
                }
            }
            guard let matchedLower = targetLower,
                  let idx = lookup.byLowerPath[matchedLower],
                  let exactPath = files[idx].first as? String else { continue }
            if let warning = validateLooseOverride(fileURL: entry.url, targetLower: matchedLower, validateRPF: validateRPF) {
                warnings.append(warning)
                continue
            }
            guard seenTargets.insert(matchedLower).inserted else { continue }
            resolved.append((exactPath, entry.url))
        }
        return (resolved, warnings)
    }

    static func previewCounts(baseManifest: URL, mods: URL) -> (packs: Int, loose: Int, warnings: [String]) {
        let cat = catalog(mods, validateResources: false)
        let packURLs = Set(cat.packs.map { $0.url.standardizedFileURL })
        guard let data = try? Data(contentsOf: baseManifest),
              let manifest = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let files = manifest["files"] as? [[Any]] else {
            return (cat.packs.count, 0, cat.problems)
        }
        let loose = resolveLooseOverrides(mods: mods, files: files, excluding: packURLs, validateRPF: true)
        return (cat.packs.count, loose.resolved.count, cat.problems + loose.warnings)
    }

    /// Builds baseline dlcList.xml matching the exact x64/dlcPacks present in baseManifest.
    static func defaultDlcList(from baseManifest: URL) -> Data? {
        guard let data = try? Data(contentsOf: baseManifest),
              let parsed = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let files = parsed["files"] as? [[Any]] else { return nil }
        var seen = Set<String>()
        var packs: [String] = []
        for entry in files {
            guard let path = entry.first as? String, path.lowercased().hasPrefix("x64/dlcpacks/") else { continue }
            let parts = path.split(separator: "/")
            if parts.count >= 3 {
                let packName = String(parts[2])
                if seen.insert(packName.lowercased()).inserted { packs.append(packName) }
            }
        }
        var xml = "<?xml version=\"1.0\" encoding=\"utf-8\"?>\n<Paths>\n"
        for pack in packs.sorted() {
            xml += "\t<Item>platform:\\dlcPacks\\\(pack)\\</Item>\n"
        }
        xml += "</Paths>\n"
        return Data(xml.utf8)
    }

    private static let liteBetaAssetPaths: [(target: String, name: String, ext: String)] = [
        ("common/data/visualsettings.dat", "visualsettings", "dat"),
        ("common/data/timecycle/w_clear.xml", "w_clear", "xml"),
        ("common/data/timecycle/w_clearing.xml", "w_clearing", "xml"),
        ("common/data/timecycle/w_clouds.xml", "w_clouds", "xml"),
        ("common/data/timecycle/w_extrasunny.xml", "w_extrasunny", "xml"),
        ("common/data/timecycle/w_foggy.xml", "w_foggy", "xml"),
        ("common/data/timecycle/w_overcast.xml", "w_overcast", "xml"),
        ("common/data/timecycle/w_rain.xml", "w_rain", "xml"),
        ("common/data/timecycle/w_smog.xml", "w_smog", "xml"),
        ("common/data/timecycle/w_snow.xml", "w_snow", "xml"),
        ("common/data/timecycle/w_snowlight.xml", "w_snowlight", "xml"),
        ("common/data/timecycle/w_thunder.xml", "w_thunder", "xml"),
        ("common/data/ui/frontend.xml", "frontend", "xml"),
        ("x64/textures/graphics.ytd", "graphics", "ytd"),
        ("x64/data/cdimages/scaleform_minimap.rpf", "scaleform_minimap", "rpf")
    ]

    private static func bundledLiteBetaOverrides(excluding existingLower: Set<String>) -> [(targetPath: String, fileURL: URL)] {
        var result: [(String, URL)] = []
        for item in liteBetaAssetPaths {
            if existingLower.contains(item.target.lowercased()) { continue }
            if let url = Bundle.main.url(forResource: item.name, withExtension: item.ext, subdirectory: "LiteBeta")
                ?? Bundle.main.url(forResource: item.name, withExtension: item.ext) {
                if item.target == "common/data/ui/frontend.xml", GameSettings.shared.minimapTop,
                   let topURL = Self.minimapTopFrontendURL(from: url) {
                    result.append((item.target, topURL))
                } else {
                    result.append((item.target, url))
                }
            }
        }
        let packURLs = Set(result.packs.map { $0.url.standardizedFileURL })
        let loosePeds = scanLoosePedSets(in: directory, excluding: packURLs, validateResources: validateResources)
        result.loosePedModels = loosePeds.sets.map(\.name)
        result.problems.append(contentsOf: loosePeds.warnings)
        return result
    }

    private struct LoosePedSet {
        let name: String
        let hasProps: Bool
        let files: [(archiveName: String, url: URL)]
    }

    private static func scanLoosePedSets(in directory: URL, excluding packURLs: Set<URL>, validateResources: Bool) -> (sets: [LoosePedSet], warnings: [String]) {
        let pedExts: Set<String> = ["ydd", "yft", "ymt", "ytd"]
        var grouped: [String: (hasProps: Bool, exts: Set<String>, files: [String: URL])] = [:]
        for entry in ModFiles.scan(directory) where entry.isEnabled {
            if packURLs.contains(entry.url.standardizedFileURL) { continue }
            let ext = entry.url.pathExtension.lowercased()
            guard pedExts.contains(ext) else { continue }
            let rawStem = entry.url.deletingPathExtension().lastPathComponent.lowercased()
            let isProp = rawStem.hasSuffix("_p") && rawStem.count > 2
            let stem = isProp ? String(rawStem.dropLast(2)) : rawStem
            guard ModPack.validName(stem) else { continue }
            var g = grouped[stem] ?? (false, [], [:])
            if isProp { g.hasProps = true }
            if !isProp { g.exts.insert(ext) }
            let archiveName = "\(rawStem).\(ext)"
            if g.files[archiveName] == nil { g.files[archiveName] = entry.url }
            grouped[stem] = g
        }
        var sets: [LoosePedSet] = []
        var warnings: [String] = []
        for (stem, g) in grouped.sorted(by: { $0.key < $1.key }) {
            // A loose ped skin needs .ydd + (.ytd or .ymt or .yft) so we don't misclassify standalone vehicle .yft/.ytd.
            guard g.exts.contains("ydd"), g.exts.contains("ytd") || g.exts.contains("ymt") || g.exts.contains("yft") else { continue }
            if validateResources {
                var legacyValid = true
                for (name, url) in g.files {
                    guard let fh = try? FileHandle(forReadingFrom: url) else { continue }
                    let hdr = fh.readData(ofLength: 8)
                    try? fh.close()
                    guard hdr.count == 8, hdr[0] == 0x52, hdr[1] == 0x53, hdr[2] == 0x43, hdr[3] == 0x37 else { continue }
                    let ver = Int(hdr[4]) | (Int(hdr[5]) << 8)
                    let ext = (name as NSString).pathExtension.lowercased()
                    let expected = ext == "ydd" ? 165 : ext == "yft" ? 162 : ext == "ytd" ? 13 : 2
                    if ver != expected {
                        warnings.append("\(name): dùng tài nguyên Enhanced (v\(ver)), hãy dùng bản Legacy.")
                        legacyValid = false
                        break
                    }
                }
                if !legacyValid { continue }
            }
            let fileList = g.files.sorted(by: { $0.key < $1.key }).map { (archiveName: $0.key, url: $0.value) }
            sets.append(LoosePedSet(name: stem, hasProps: g.hasProps, files: fileList))
        }
        return (sets, warnings)
    }

    private static func buildLoosePedDLC(sets: [LoosePedSet], into runtime: URL) throws -> ModPack? {
        guard !sets.isEmpty else { return nil }
        var pedInputs: [RPF7Writer.FileInput] = []
        var pedItemsXML = ""
        for set in sets {
            for f in set.files {
                let data = try Data(contentsOf: f.url, options: .mappedIfSafe)
                pedInputs.append(RPF7Writer.FileInput(path: f.archiveName, data: data))
            }
            let propsName = set.hasProps ? "\(set.name)_p" : "null"
            pedItemsXML += """
                <Item>
                  <Name>\(set.name)</Name>
                  <PropsName>\(propsName)</PropsName>
                  <ClipDictionaryName>move_m@generic</ClipDictionaryName>
                  <ExpressionDictionaryName>null</ExpressionDictionaryName>
                  <ExpressionName>null</ExpressionName>
                  <Pedtype>CIVMALE</Pedtype>
                  <MovementClipSet>move_m@generic</MovementClipSet>
                  <StrafeClipSet>move_ped_strafing</StrafeClipSet>
                  <MovementClipSets />
                  <InjuredStrafeClipSet>move_ped_strafing_injured</InjuredStrafeClipSet>
                  <FullBodyDamageClipSet>dam_ko</FullBodyDamageClipSet>
                  <AdditiveDamageClipSet>dam_ad</AdditiveDamageClipSet>
                  <DefaultGestureClipSet>ANIM_GROUP_GESTURE_M_GENERIC</DefaultGestureClipSet>
                  <FacialClipsetGroupName>facial_clipset_group_gen_male</FacialClipsetGroupName>
                  <DefaultVisemeClipSet>ANIM_GROUP_VISEMES_M_LO</DefaultVisemeClipSet>
                  <SidestepClipSet>CLIP_SET_ID_INVALID</SidestepClipSet>
                  <PoseMatcherName>Male</PoseMatcherName>
                  <PoseMatcherProneName>Male_prone</PoseMatcherProneName>
                  <GetupSetHash>NMBS_GENERIC_GETUPS</GetupSetHash>
                  <CreatureMetadataName>null</CreatureMetadataName>
                  <DecisionMakerName>DEFAULT</DecisionMakerName>
                  <MotionTaskDataSetName>STANDARD_PED</MotionTaskDataSetName>
                  <DefaultTaskDataSetName>STANDARD_PED</DefaultTaskDataSetName>
                  <PedCapsuleName>STANDARD_MALE</PedCapsuleName>
                  <PedLayoutName />
                  <PedComponentSetName />
                  <PedComponentClothName />
                  <PedIKSettingsName />
                  <TaskDataName />
                  <IsStreamedGfx value="false" />
                  <AmbulanceShouldRespondTo value="true" />
                  <CanRideBikeWithNoHelmet value="false" />
                  <CanSpawnInCar value="true" />
                  <IsHeadBlendPed value="false" />
                  <bOnlyBulkyItemVariations value="false" />
                  <RelationshipGroup>CIVMALE</RelationshipGroup>
                  <NavCapabilitiesName>STANDARD_PED</NavCapabilitiesName>
                  <PerceptionInfo>DEFAULT_PERCEPTION</PerceptionInfo>
                  <DefaultBrawlingStyle>BS_AI</DefaultBrawlingStyle>
                  <DefaultUnarmedWeapon>WEAPON_UNARMED</DefaultUnarmedWeapon>
                  <Personality>Streamed_Male</Personality>
                  <CombatInfo>DEFAULT</CombatInfo>
                  <VfxInfoName>VFXPEDINFO_HUMAN_GENERIC</VfxInfoName>
                  <AmbientClipsForFlee>FLEE</AmbientClipsForFlee>
                  <Radio1>RADIO_GENRE_POP</Radio1>
                  <Radio2>RADIO_GENRE_PUNK</Radio2>
                  <FUpOffset value="0.000000" />
                  <RUpOffset value="0.000000" />
                  <FFrontOffset value="0.000000" />
                  <RFrontOffset value="0.147000" />
                  <MinActivationImpulse value="20.000000" />
                  <Stubble value="0.000000" />
                  <HDDist value="3.000000" />
                  <TargetingThreatModifier value="1.000000" />
                  <KilledPerceptionRangeModifer value="-1.000000" />
                  <Sexiness />
                  <Age value="0" />
                  <MaxPassengersInCar value="0" />
                  <ExternallyDrivenDOFs />
                  <PedVoiceGroup>MALE_GENERIC_PVG</PedVoiceGroup>
                  <AnimalAudioObject />
                  <AbilityType>SAT_NONE</AbilityType>
                  <ThermalBehaviour>TB_WARM</ThermalBehaviour>
                  <SuperconductsElectricity value="false" />
                  <ChargeGoalParam>CGP_NONE</ChargeGoalParam>
                  <DefaultAmbientPedModel />
                  <ScenarioOverride />
                  <GroupName />
                  <MinTimeBeforeScenario value="0.000000" />
                  <MaxTimeBeforeScenario value="0.000000" />
                  <RagdollType value="0" />
                  <HasLowLodPhysics value="false" />
                  <ThermalScale value="1.000000" />
                </Item>\n
            """
        }
        let pedsRPF = try RPF7Writer.build(files: pedInputs)
        let pedsMeta = """
        <?xml version="1.0" encoding="UTF-8"?>
        <CPedModelInfo__InitDataList>
          <InitDatas>
        \(pedItemsXML)  </InitDatas>
        </CPedModelInfo__InitDataList>
        """
        let setup2XML = """
        <?xml version="1.0" encoding="UTF-8"?>
        <SSetupData>
          <deviceName>dlc_subinpeds</deviceName>
          <datFile>content.xml</datFile>
          <timeStamp>04/12/2026 12:00:00</timeStamp>
          <nameHash>subinpeds</nameHash>
          <contentChangeSetGroups>
            <Item>
              <NameHash>GROUP_STARTUP</NameHash>
              <ContentChangeSets>
                <Item>SUBINPEDS_AUTOGEN</Item>
              </ContentChangeSets>
            </Item>
          </contentChangeSetGroups>
          <startupScript />
          <scriptCallstackSize value="0" />
          <type>EXTRACONTENT_COMPAT_PACK</type>
          <order value="100" />
          <minorOrder value="0" />
          <isLevelPack value="false" />
          <dependencyPackHash />
          <requiredVersion />
          <subPackCount value="0" />
        </SSetupData>
        """
        let contentXML = """
        <?xml version="1.0" encoding="UTF-8"?>
        <CDataFileMgr__ContentsOfDataFileXml>
          <disabledFiles />
          <includedXmlFiles />
          <includedDataFiles />
          <dataFiles>
            <Item>
              <filename>dlc_subinpeds:/peds.rpf</filename>
              <fileType>RPF_FILE</fileType>
              <overlay value="false" />
              <disabled value="true" />
              <persistent value="true" />
            </Item>
            <Item>
              <filename>dlc_subinpeds:/common/data/peds.meta</filename>
              <fileType>PED_METADATA_FILE</fileType>
              <overlay value="false" />
              <disabled value="true" />
              <persistent value="false" />
            </Item>
          </dataFiles>
          <contentChangeSets>
            <Item>
              <changeSetName>SUBINPEDS_AUTOGEN</changeSetName>
              <filesToInvalidate />
              <filesToDisable />
              <filesToEnable>
                <Item>dlc_subinpeds:/peds.rpf</Item>
                <Item>dlc_subinpeds:/common/data/peds.meta</Item>
              </filesToEnable>
              <txdToLoad />
              <txdToUnload />
              <residentResources />
              <unregisterResources />
            </Item>
          </contentChangeSets>
          <patchFiles />
        </CDataFileMgr__ContentsOfDataFileXml>
        """
        let dlcData = try RPF7Writer.build(files: [
            RPF7Writer.FileInput(path: "setup2.xml", data: Data(setup2XML.utf8)),
            RPF7Writer.FileInput(path: "content.xml", data: Data(contentXML.utf8)),
            RPF7Writer.FileInput(path: "peds.rpf", data: pedsRPF),
            RPF7Writer.FileInput(path: "common/data/peds.meta", data: Data(pedsMeta.utf8))
        ])
        let dir = runtime.appendingPathComponent("subinpeds", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let dlcURL = dir.appendingPathComponent("dlc.rpf")
        try dlcData.write(to: dlcURL, options: .atomic)
        return try ModPack(url: dlcURL, validateResources: false)
    }

    private static func minimapTopFrontendURL(from source: URL) -> URL? {
        guard var text = try? String(contentsOf: source, encoding: .utf8),
              let startRange = text.range(of: "<minimap "),
              let endRange = text.range(of: "</minimap>", range: startRange.upperBound..<text.endIndex) else {
            return nil
        }
        let block = text[startRange.lowerBound..<endRange.upperBound]
        let patchedBlock = block.replacingOccurrences(of: "alignY=\"B\"", with: "alignY=\"T\"")
        text.replaceSubrange(startRange.lowerBound..<endRange.upperBound, with: patchedBlock)
        guard let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first else { return nil }
        let outDir = caches.appendingPathComponent("LiteBeta", isDirectory: true)
        try? FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)
        let outURL = outDir.appendingPathComponent("frontend_top.xml")
        do {
            try text.write(to: outURL, atomically: true, encoding: .utf8)
            return outURL
        } catch {
            return nil
        }
    }

    /// Builds a manifest overlay. Original game files and their sizes remain untouched.
    static func prepare(baseManifest: URL, mods: URL, runtime: URL, dlcList: Data) throws -> (URL, Catalog) {
        var catalog = Self.catalog(mods)
        guard var manifest = try JSONSerialization.jsonObject(with: Data(contentsOf: baseManifest)) as? [String: Any],
              var files = manifest["files"] as? [[Any]] else { throw ModError("Manifest gốc không hợp lệ.") }
        var indexByLowerPath = manifestLookup(files).byLowerPath
        let packURLs = Set(catalog.packs.map { $0.url.standardizedFileURL })
        let loosePeds = scanLoosePedSets(in: mods, excluding: packURLs, validateResources: true)
        if !loosePeds.sets.isEmpty {
            try FileManager.default.createDirectory(at: runtime, withIntermediateDirectories: true)
            if let pedPack = try? buildLoosePedDLC(sets: loosePeds.sets, into: runtime) {
                catalog.packs.append(pedPack)
            }
        }
        let looseResult = resolveLooseOverrides(mods: mods, files: files, excluding: packURLs, validateRPF: true)
        let userOverridden = Set(looseResult.resolved.map { $0.targetPath.lowercased() })
        let betaOverrides = bundledLiteBetaOverrides(excluding: userOverridden)
        let looseOverrides = looseResult.resolved + betaOverrides
        catalog.problems.append(contentsOf: looseResult.warnings)
        catalog.looseCount = looseOverrides.count
        catalog.loosePaths = looseOverrides.map(\.targetPath)
        guard !catalog.packs.isEmpty || !looseOverrides.isEmpty else { return (baseManifest, catalog) }
        try FileManager.default.createDirectory(at: runtime, withIntermediateDirectories: true)
        var overrides: [String: String] = [:]
        func add(_ path: String, file: URL) throws {
            let size = try file.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
            if let index = indexByLowerPath[path.lowercased()], let original = files[index].first as? String {
                // Preserve indices used by preloader/cache and by the engine.
                files[index][1] = size; overrides[original] = file.path
            } else {
                indexByLowerPath[path.lowercased()] = files.count
                files.append([path, size, 0]); overrides[path] = file.path
            }
        }
        for (path, file) in looseOverrides {
            try add(path, file: file)
        }
        if !catalog.packs.isEmpty {
            guard var xml = String(data: dlcList, encoding: .utf8),
                  xml.range(of: "</Paths>", options: .caseInsensitive) != nil else { throw ModError("Thiếu danh sách DLC gốc hợp lệ.") }
            if xml.hasPrefix("\u{FEFF}") { xml.removeFirst() }
            for pack in catalog.packs {
                let prefix = "x64/dlcPacks/" + pack.name + "/"
                try add(prefix + "dlc.rpf", file: pack.url)
                for (name, entry) in [("setup2.xml", pack.setup2Entry), ("content.xml", pack.contentEntry)] {
                    let target = runtime.appendingPathComponent(pack.name + "-" + name)
                    try pack.archive.metadata(entry).write(to: target, options: .atomic)
                    try add(prefix + name, file: target)
                }
                // This engine mounts DLC through platform:\dlcPacks, not update/x64/dlcpacks.
                let path = "platform:\\dlcPacks\\" + pack.name + "\\"
                if !xml.lowercased().contains(path.lowercased()) {
                    if let range = xml.range(of: "</Paths>", options: .caseInsensitive) {
                        xml.replaceSubrange(range, with: "\t<Item>" + path + "</Item>\n" + xml[range])
                    }
                }
            }
            let list = runtime.appendingPathComponent("dlcList.xml")
            try Data(xml.utf8).write(to: list, options: .atomic)
            try add("common/data/dlcList.xml", file: list)
        }
        manifest["files"] = files; manifest["_mugoatOverrides"] = overrides
        let output = runtime.appendingPathComponent("manifest.json")
        try JSONSerialization.data(withJSONObject: manifest, options: [.sortedKeys]).write(to: output, options: .atomic)
        return (output, catalog)
    }

    static func importPack(_ source: URL, into mods: URL) throws -> ModPack {
        let pack = try ModPack(url: source), directory = mods.appendingPathComponent(pack.name)
        let fm = FileManager.default
        try fm.createDirectory(at: directory, withIntermediateDirectories: true)
        let temporary = directory.appendingPathComponent("import-" + UUID().uuidString + ".rpf")
        let target = directory.appendingPathComponent("dlc.rpf")
        try fm.copyItem(at: source, to: temporary)
        defer { try? fm.removeItem(at: temporary) }
        if fm.fileExists(atPath: target.path) { _ = try fm.replaceItemAt(target, withItemAt: temporary) }
        else { try fm.moveItem(at: temporary, to: target) }
        return try ModPack(url: target)
    }
}
