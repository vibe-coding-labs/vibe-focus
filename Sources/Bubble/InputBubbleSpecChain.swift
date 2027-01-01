import Foundation
import CoreGraphics

// Sources/Bubble/InputBubbleSpecChain.swift — 输入气泡主题/样式共享框架层（T3，2027-01-01）
//
// 职责：
// 1. InputBubbleSpecChainResolver：用户主题（bubble-themes.json）与用户样式
//    （bubble-styles.json）共用的 parent 链拓扑解析器——三形态宽容解码、id 索引、
//    多 parent 回退链、成环/缺失 parent/解析中断告警、局部告警前缀拼装。两端的
//    既有告警文案由 InputBubbleSpecChainTexts 逐字保留（行文差异只在数据里）。
// 2. InputBubbleFileWatch：用户文件热重载判定（exists+mtime+size+FNV-1a 内容哈希），
//    供设置页/控制器轮询与 Linux 纯逻辑直测使用。
//
// 线程模型：全部为纯值/纯函数，无 @MainActor 状态，Linux 纯逻辑通道直接编译。

// MARK: - 共享告警文案（逐字保留既有措辞；新字段/新模式追加新文案）

struct InputBubbleSpecChainTexts: Sendable {
    let fileName: String
    let noun: String
    let defaultID: String

    var invalidJSON: String {
        "\(fileName) 不是合法 JSON，已忽略全部自定义\(noun)"
    }
    var topLevelInvalid: String {
        "\(fileName) 顶层必须是数组或对象，已忽略全部自定义\(noun)"
    }
    var badEntry: String {
        "\(fileName) 中有一条无法解析的条目，已跳过"
    }
    var missingID: String {
        "用户\(noun)缺少 id，已跳过"
    }
    func duplicateID(_ id: String) -> String {
        "用户\(noun) id 重复（\(id)），后一条生效"
    }
    func cycle(_ chain: String, _ id: String) -> String {
        "用户\(noun) parent 成环（\(chain) -> \(id)），其 parent 回落 \(defaultID)"
    }
    func missingParent(_ id: String, _ parentID: String) -> String {
        "用户\(noun) \(id) 的 parent（\(parentID)）不存在，回落 \(defaultID)"
    }
    func unresolved(_ id: String) -> String {
        "用户\(noun) \(id) 解析中断（parent 链不可达），已跳过"
    }
    func unsupportedVersion(_ id: String, _ version: Int) -> String {
        "用户\(noun) \(id) 的 version（\(version)）不受支持，按当前格式解析"
    }

    static let bubbleTheme = InputBubbleSpecChainTexts(
        fileName: "bubble-themes.json", noun: "主题", defaultID: "cream")
    static let bubbleStyle = InputBubbleSpecChainTexts(
        fileName: "bubble-styles.json", noun: "样式", defaultID: "standard")
}

// MARK: - 共享 parent 链拓扑解析器

/// 主题与版式样式共用的依赖拓扑解析器。输入直接来自 JSON 字节，输出
/// `(specs: [id: Spec], warnings: [String])`——告警顺序与旧实现逐字一致：
/// 顶层/条目解码 → 缺 id/重复 id → 递归 parent 链（成环/缺失）→ version 告警
/// → 合并局部告警（`id: 文案` 前缀）→ 未解析中断。
///
/// 多 parent 扩展：`parentCandidates` 返回候选链（主 parent 在前，`parents`
/// 数组顺延）；按序命中内置或递归解析出的用户文档，第一个可用者生效；
/// 全部不可用时对主候选报「parent 不存在，回落默认」，与单 parent 行为逐字兼容。
enum InputBubbleSpecChainResolver {

    struct Config<Document, Spec> {
        let texts: InputBubbleSpecChainTexts
        let topKey: String
        let decodeElement: ([String: Any]) -> Document?
        let idOf: (Document) -> String
        let parentCandidates: (Document) -> [String]
        let versionOf: (Document) -> Int?
        let merge: (Document, Spec, String, inout [String]) -> Spec
    }

    /// 字典 → 文档解码（数组坏条目与单对象形态共用；与旧 decodeDocuments 同口径）。
    static func decode<D: Decodable>(_ type: D.Type, from dict: [String: Any]) -> D? {
        guard let docData = try? JSONSerialization.data(withJSONObject: dict),
              let doc = try? JSONDecoder().decode(type, from: docData) else { return nil }
        return doc
    }

    /// 从候选链剔除空串与重复项，保持顺序。
    static func normalizedCandidates(primary: String?, extra: [String]?) -> [String] {
        var out: [String] = []
        if let primary, !primary.isEmpty { out.append(primary) }
        if let extra {
            for item in extra where !item.isEmpty && !out.contains(item) {
                out.append(item)
            }
        }
        return out
    }

    static func parse<Document, Spec>(
        data: Data,
        builtinsByID: [String: Spec],
        defaultSpec: Spec,
        config: Config<Document, Spec>
    ) -> (specs: [String: Spec], warnings: [String]) {
        var warnings: [String] = []
        guard let raw = try? JSONSerialization.jsonObject(with: data) else {
            return ([:], [config.texts.invalidJSON])
        }
        // 形态宽容：数组 = 文档列表；{topKey: [...]} = 列表；其它对象 = 单个文档
        let documents: [Document]
        if let dict = raw as? [String: Any], let array = dict[config.topKey] as? [Any] {
            documents = decodeArray(array, config: config, warnings: &warnings)
        } else if let array = raw as? [Any] {
            documents = decodeArray(array, config: config, warnings: &warnings)
        } else if let dict = raw as? [String: Any], let doc = config.decodeElement(dict) {
            documents = [doc]
        } else {
            return ([:], [config.texts.topLevelInvalid])
        }

        // 先建「原始文档」索引，再按 parent 依赖顺序解析（最多 N 轮，防环）
        var byID: [String: Document] = [:]
        for doc in documents {
            let rawID = config.idOf(doc)
            guard !rawID.isEmpty else {
                warnings.append(config.texts.missingID)
                continue
            }
            if byID[rawID] != nil {
                warnings.append(config.texts.duplicateID(rawID))
            }
            byID[rawID] = doc
        }

        var resolved: [String: Spec] = [:]
        var resolvedFallback: Set<String> = []
        var pending = Set(byID.keys)

        // 解析结果带 fallback 标记：候选链上某文档回落了 defaultSpec（成环/父缺失）
        // → 该结果不「干净」，多 parent 场景继续尝试下一个候选（绕环回退）。
        // 单 candidate 场景与旧行为逐字一致（拿到的就是回落默认值的合并结果）。
        func resolve(_ id: String, stack: [String]) -> (spec: Spec, fallback: Bool)? {
            if let done = resolved[id] { return (done, resolvedFallback.contains(id)) }
            guard let doc = byID[id] else { return nil }
            guard !stack.contains(id) else {
                warnings.append(config.texts.cycle(stack.joined(separator: " -> "), id))
                return nil
            }
            let candidates = config.parentCandidates(doc)
            var parent: Spec?
            var parentFallback = false
            var firstFallback: Spec?
            for candidate in candidates {
                if let builtin = builtinsByID[candidate] {
                    parent = builtin
                    parentFallback = false
                    firstFallback = nil
                    break
                } else if let inherited = resolve(candidate, stack: stack + [id]) {
                    if !inherited.fallback {
                        parent = inherited.spec
                        parentFallback = false
                        firstFallback = nil
                        break
                    }
                    if firstFallback == nil { firstFallback = inherited.spec }
                }
            }
            if parent == nil, let fallback = firstFallback {
                parent = fallback
                parentFallback = true
            }
            if parent == nil {
                if let primary = candidates.first {
                    warnings.append(config.texts.missingParent(id, primary))
                }
                parent = defaultSpec
                parentFallback = true
            }
            if let version = config.versionOf(doc), version != 1 {
                warnings.append(config.texts.unsupportedVersion(id, version))
            }
            var localWarnings: [String] = []
            let merged = config.merge(doc, parent!, id, &localWarnings)
            warnings.append(contentsOf: localWarnings.map { "\(id): \($0)" })
            resolved[id] = merged
            if parentFallback { resolvedFallback.insert(id) }
            pending.remove(id)
            return (merged, parentFallback)
        }

        // 依赖拓扑未定向：反复尝试直到一轮无进展（剩余 = 环/坏 parent，兜底默认）
        var progressed = true
        while progressed && !pending.isEmpty {
            progressed = false
            for id in Array(pending) {
                let before = Set(resolved.keys)
                guard let outcome = resolve(id, stack: []) else { continue }
                progressed = true
                // 顶层结果干净（如 b 绕环后命中第二候选 sakura）：DFS 途中为绕环临时
                // 落盘的 fallback 条目退回 pending，下一轮按新底座重新解析（a 跟随 b）。
                if !outcome.fallback {
                    let tentative = resolved.keys.filter { !before.contains($0) && resolvedFallback.contains($0) }
                    for stale in tentative {
                        resolved.removeValue(forKey: stale)
                        resolvedFallback.remove(stale)
                        pending.insert(stale)
                    }
                }
            }
        }
        for id in pending {
            warnings.append(config.texts.unresolved(id))
        }
        return (resolved, warnings)
    }

    private static func decodeArray<Document, Spec>(
        _ array: [Any],
        config: Config<Document, Spec>,
        warnings: inout [String]
    ) -> [Document] {
        array.compactMap { element in
            guard let dict = element as? [String: Any],
                  let doc = config.decodeElement(dict) else {
                warnings.append(config.texts.badEntry)
                return nil
            }
            return doc
        }
    }
}

// MARK: - 用户文件热重载判定（mtime + 内容哈希）

/// 用户文件快照：存在性 + 修改时间 + 大小 + FNV-1a 内容哈希（64 位）。
struct InputBubbleFileSnapshot: Equatable, Sendable {
    let exists: Bool
    let mtime: TimeInterval
    let size: Int
    let contentHash: UInt64

    static let missing = InputBubbleFileSnapshot(exists: false, mtime: 0, size: 0, contentHash: 0)
}

enum InputBubbleFileWatch {
    /// FNV-1a 64 位（顺序稳定、无随机种子；跨进程一致——只做变化检测不做安全用途）。
    static func fnv1a(_ data: Data) -> UInt64 {
        var hash: UInt64 = 0xcbf29ce484222325
        for byte in data {
            hash ^= UInt64(byte)
            hash = hash &* 0x100000001b3
        }
        return hash
    }

    static func snapshot(of path: String) -> InputBubbleFileSnapshot {
        let fm = FileManager.default
        guard fm.fileExists(atPath: path) else { return .missing }
        let attrs = (try? fm.attributesOfItem(atPath: path)) ?? [:]
        let mtime = (attrs[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0
        let size = (attrs[.size] as? NSNumber)?.intValue ?? 0
        let data = (try? Data(contentsOf: URL(fileURLWithPath: path))) ?? Data()
        return InputBubbleFileSnapshot(
            exists: true, mtime: mtime, size: size, contentHash: fnv1a(data))
    }

    /// 两次快照不同（内容/存在性/mtime/大小任一变化）→ 需要重新加载。
    static func needsReload(
        previous: InputBubbleFileSnapshot, current: InputBubbleFileSnapshot
    ) -> Bool {
        previous != current
    }
}

// MARK: - 热重载通知（设置页/控制器/历史面板订阅传播）

extension Notification.Name {
    /// 用户主题/样式文件内容变化并已重载（热重载传播：控制器热刷面板与历史面板、
    /// 设置页刷新告警与候选项）。发送方是 reloadUserThemes/reloadUserStyles，
    /// 订阅方只读缓存不再触发 reload（无反馈环）。
    static let inputBubbleUserFilesDidReload = Notification.Name("InputBubbleUserFilesDidReload")
}

// MARK: - 文档字段清单（JSON Schema 与 resolver 字段的一致性事实源）

/// 从文档值模型的存储属性（Mirror）派生全字段清单；Linux 纯逻辑测试用它校验
/// Resources/schema/*.schema.json 的 properties 与 resolver 实际读取字段一致。
enum InputBubbleSpecFieldCatalog {
    /// 主题文档全字段（含 T2 全链路 token 与 T3 组合 profile 扩展）。
    static var themeFields: [String] {
        Mirror(reflecting: BubbleThemeDocument()).children.compactMap(\.label).sorted()
    }

    /// 版式样式文档全字段（含 T2 几何 token 与 T3 version/parents）。
    static var styleFields: [String] {
        Mirror(reflecting: BubbleStyleDocument()).children.compactMap(\.label).sorted()
    }

    /// 读取仓库内 Resources/schema/<name>.json 并解析为 properties 键集合。
    /// 返回 nil = 文件缺失或不是合法 JSON（调用方容忍并跳过断言）。
    static func schemaProperties(name: String, root: String = FileManager.default.currentDirectoryPath) -> [String]? {
        let path = (root as NSString).appendingPathComponent("Resources/schema/\(name).schema.json")
        guard let data = try? Data(contentsOf: URL(fileURLWithPath: path)),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let properties = obj["properties"] as? [String: Any] else { return nil }
        return properties.keys.sorted()
    }
}
