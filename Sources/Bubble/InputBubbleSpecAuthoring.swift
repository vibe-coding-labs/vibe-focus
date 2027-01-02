import Foundation

// Sources/Bubble/InputBubbleSpecAuthoring.swift — 气泡主题 / 版式样式「自建·校验·合并」纯逻辑（T4，2027-01-02）。
//
// 职责：
// - parseEntryObject：--file/--stdin 读到的 JSON 解析为单条目对象（单对象 / {themes:[...]} 单元素 / {styles:[...]} 单元素）；
// - buildDocument：以 parent 继承 + --set 点号嵌套覆写 / --file 整条底稿，产出可写 JSON 对象（未知键原样保留）；
// - mergeIntoFile：保留顶层未知键与其它条目对象，仅替换/追加同 id 条目；顶层非法拒绝写；
// - classify：把共享解析器（InputBubbleSpecChainResolver）的告警字符串分为硬 errors / 宽容 warnings；
// - templateObject：解析 exampleJSON() 为字典（CLI template/validate 可照抄）。
//
// 线程模型：纯函数，无状态；访问 @MainActor 目录缓存（模板/内置 id/告警文本）时用
// MainActor.assumeIsolated 包装——CLI 侧经 OnMain 保证主线程，Linux 纯逻辑测试在主线程直调。
// 本文件进 Tests/Linux/pure_logic_files.txt（不 import AppKit / CoreGraphics 以外任何平台框架）。

enum InputBubbleSpecAuthoring {

    enum Kind: String, Sendable {
        case theme
        case style
    }

    // MARK: - 常量

    static let invalidJSONMessage = "不是合法 JSON"
    static let unknownFieldPrefix = "未知字段（"

    /// kind 对应的用户文件名 / 顶层数组键 / 内置 id 列表 / 默认 parent。
    static func topKey(_ kind: Kind) -> String { kind == .theme ? "themes" : "styles" }
    static func fileName(_ kind: Kind) -> String {
        kind == .theme ? "bubble-themes.json" : "bubble-styles.json"
    }
    static func defaultParent(_ kind: Kind) -> String {
        MainActor.assumeIsolated {
            kind == .theme ? "cream" : InputBubbleStyleCatalog.defaultStyleID
        }
    }
    @MainActor
    static func builtinIDs(_ kind: Kind) -> [String] {
        kind == .theme ? InputBubbleThemeCatalog.knownThemeIDs : InputBubbleStyleCatalog.knownStyleIDs
    }
    static func knownFields(_ kind: Kind) -> [String] {
        kind == .theme
            ? InputBubbleSpecFieldCatalog.themeFields
            : InputBubbleSpecFieldCatalog.styleFields
    }
    static func chainTexts(_ kind: Kind) -> InputBubbleSpecChainTexts {
        kind == .theme ? .bubbleTheme : .bubbleStyle
    }

    // MARK: - 单条目 JSON 解析（--file / --stdin）

    /// 把 --file/--stdin 的 JSON 解析为单条目对象。
    /// 接受：顶层单对象；`{themes:[{...}]}` / `{styles:[{...}]}` 单元素数组；`[{...}]` 单元素数组。
    /// 其它形态（非法 JSON / 空数组 / 多元素 / 非对象元素）→ error，object 为 nil。
    static func parseEntryObject(kind: Kind, data: Data) -> (object: [String: Any]?, error: String?) {
        let raw = try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed])
        guard let raw else {
            return (nil, "\(fileName(kind)) 输入不是合法 JSON")
        }
        if let dict = raw as? [String: Any] {
            let top = topKey(kind)
            if let list = dict[top] as? [Any] {
                return singleEntry(list, kind: kind, wrapper: top)
            }
            if dict[top] != nil {
                return (nil, "输入 JSON 的 \(top) 必须是数组")
            }
            return (dict, nil)
        }
        if let list = raw as? [Any] {
            return singleEntry(list, kind: kind, wrapper: nil)
        }
        return (nil, "输入 JSON 顶层必须是对象或 \(topKey(kind)) 数组")
    }

    private static func singleEntry(
        _ list: [Any], kind: Kind, wrapper: String?
    ) -> (object: [String: Any]?, error: String?) {
        guard list.count == 1 else {
            return (nil, "输入 JSON 的 \(wrapper ?? topKey(kind)) 必须恰好包含 1 条条目（实际 \(list.count) 条）")
        }
        guard let object = list[0] as? [String: Any] else {
            return (nil, "输入 JSON 的条目必须是对象")
        }
        return (object, nil)
    }

    // MARK: - 文档构建（--from + --set / --file 底稿）

    /// 产出可写 JSON 条目（字段均为 JSON 值；未知键原样保留并回 warning）。
    /// - id：必填（调用方保证非空）；
    /// - from：继承 parent（缺省 cream / standard）；baseObject 自带 parent 时仍以 build 期参数优先（后者覆盖）；
    /// - sets：`key=value` 逐条应用（点号嵌套：background.light/.dark、headingFontSizes.2、
    ///   roleFonts.body.family/size/weight、font.family/size/weight、style.<样式字段>、styleParent、styleRef）；
    /// - baseObject：来自 --file/--stdin，作文档字段底稿；未知键原样保留。
    static func buildDocument(
        kind: Kind,
        id: String,
        name: String?,
        from: String?,
        sets: [String],
        baseObject: [String: Any]?,
        home: String
    ) -> (object: [String: Any], errors: [String], warnings: [String]) {
        var errors: [String] = []
        var warnings: [String] = []
        let trimmedID = id.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmedID.isEmpty {
            return ([:], ["缺少 id（用 --id 指定，或在 --file/--stdin 条目内写 id）"], [])
        }
        let builtin = MainActor.assumeIsolated { builtinIDs(kind) }
        if builtin.contains(trimmedID) {
            return ([:], ["id（\(trimmedID)）与内置\(kind == .theme ? "主题" : "样式")冲突，请换一个 id"], [])
        }

        let fields = knownFields(kind)
        let fieldSet = Set(fields)
        var obj: [String: Any]
        if let base = baseObject {
            obj = base
            // 未知键扫描（底稿里的非字段键原样保留并提示）
            for key in base.keys.sorted() where !fieldSet.contains(key) {
                warnings.append("\(unknownFieldPrefix)\(key)），原样保留")
            }
        } else {
            obj = [:]
        }

        // 继承基底：显式 --from 优先，其次底稿 parent，缺省默认 parent
        let explicitParent = (from ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let baseParent = (obj["parent"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let effectiveParent = !explicitParent.isEmpty ? explicitParent : (baseParent.isEmpty ? defaultParent(kind) : baseParent)
        if obj["parent"] == nil || (obj["parent"] as? String)?.isEmpty == true {
            obj["parent"] = effectiveParent
        } else if !explicitParent.isEmpty {
            obj["parent"] = explicitParent
        }
        // 缺省 version 1（缺省解析同 1；写入时补上便于阅读）
        if obj["version"] == nil { obj["version"] = 1 }

        // 若指定 --from 且 parent 链存在时，可把 parent 的「可读文档字段」合并进来？
        // 契约（§2.1）：**不做解析后回填**，保留用户原 JSON 的可读性——只写 parent 引用即可。
        // 但需先在 home 用户文件中确认 parent 可用性？交给调用方预校验（parseUser*）。

        // id / name 强制覆盖
        obj["id"] = trimmedID
        if let name {
            let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmedName.isEmpty { obj["name"] = trimmedName }
        }

        // --set 逐条应用
        for entry in sets {
            guard let eq = entry.firstIndex(of: "=") else {
                errors.append("--set 参数缺少等号（\(entry)）")
                continue
            }
            let key = String(entry[..<eq]).trimmingCharacters(in: .whitespacesAndNewlines)
            let rawValue = String(entry[entry.index(after: eq)...])
            if key.isEmpty {
                errors.append("--set 参数缺少键名（\(entry)）")
                continue
            }
            let value = parseScalar(rawValue)
            applySet(kind: kind, key: key, value: value, to: &obj,
                     fieldSet: fieldSet, warnings: &warnings, errors: &errors)
        }

        return (obj, errors, warnings)
    }

    /// 与 `AgentCLIRouter.parseCLIValue` 同语义的标量解析（纯逻辑通道不引入 AgentCLI 层）：
    /// true/false → Bool，整数 → Int，小数 → Double，其余 String。
    static func parseScalar(_ raw: String) -> Any {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed == "true" { return true }
        if trimmed == "false" { return false }
        if let intValue = Int(trimmed) { return intValue }
        if let doubleValue = Double(trimmed), trimmed.contains(".") || trimmed.contains("e") || trimmed.contains("E") {
            return doubleValue
        }
        return raw
    }

    /// 应用一条点号嵌套 --set。未知顶层键写入并给 warning。
    private static func applySet(
        kind: Kind,
        key: String,
        value: Any,
        to obj: inout [String: Any],
        fieldSet: Set<String>,
        warnings: inout [String],
        errors: inout [String]
    ) {
        let parts = key.split(separator: ".", omittingEmptySubsequences: false).map(String.init)
        if parts.contains(where: { $0.isEmpty }) {
            errors.append("--set 键非法（\(key)）")
            return
        }
        let head = parts[0]
        if parts.count > 3 {
            errors.append("--set \(key) 层级过深（最多 3 级点号键）")
            return
        }
        // 未知顶层键：写入并提示
        if !fieldSet.contains(head) && head != "style" {
            if parts.count == 1 {
                obj[head] = value
                warnings.append("\(unknownFieldPrefix)\(head)），原样保留")
                return
            }
            // 嵌套未知键：原样写入到嵌套字典，并给 warning
            var nested = obj[head] as? [String: Any] ?? [:]
            if parts.count == 2 {
                nested[parts[1]] = value
            } else if var inner = nested[parts[1]] as? [String: Any] {
                inner[parts[2]] = value
                nested[parts[1]] = inner
            } else {
                nested[parts[1]] = [parts[2]: value]
            }
            obj[head] = nested
            warnings.append("\(unknownFieldPrefix)\(head)），原样保留")
            return
        }
        if parts.count == 1 {
            if kind == .theme && head == "style" {
                // 单值 style 覆盖不是合法形态（应为对象或字段点号）
                errors.append("--set style 请写成 style.<字段>=<值>（内联样式文档）")
                return
            }
            obj[head] = value
            return
        }
        // 点号嵌套
        if parts.count == 2 {
            let child = parts[1]
            switch (kind, head) {
            case (.theme, "background"), (.theme, "border"), (.theme, "accent"), (.theme, "accentPeach"),
                 (.theme, "text"), (.theme, "dim"), (.theme, "hint"), (.theme, "buttonText"),
                 (.theme, "codeBackground"), (.theme, "draftBadge"), (.theme, "rowFill"), (.theme, "rowBorder"):
                if child == "light" || child == "dark" {
                    var pair = obj[head] as? [String: Any] ?? [:]
                    if let single = obj[head] as? String, pair.isEmpty {
                        pair["light"] = single
                        pair["dark"] = single
                    }
                    pair[child] = value
                    obj[head] = pair
                } else {
                    errors.append("--set \(key) 未知颜色槽（只支持 .light / .dark）")
                }
            case (.theme, "headingFontSizes"):
                if let level = Int(child), (1...6).contains(level) {
                    var map = obj[head] as? [String: Any] ?? [:]
                    map[child] = value
                    obj[head] = map
                } else {
                    errors.append("--set \(key) 键非法（应为 1…6）")
                }
            case (.theme, "font"):
                if ["family", "size", "weight"].contains(child) {
                    var font = obj[head] as? [String: Any] ?? [:]
                    if let single = obj[head] as? String, font.isEmpty {
                        font["family"] = single
                    }
                    font[child] = value
                    obj[head] = font
                } else {
                    errors.append("--set \(key) 未知字体属性（只支持 .family/.size/.weight）")
                }
            case (.theme, "style"):
                var style = obj["style"] as? [String: Any] ?? [:]
                style[child] = value
                obj["style"] = style
            default:
                if kind == .style {
                    errors.append("--set \(key) 不是样式标量字段（样式全部 100 字段均为顶层键）")
                } else {
                    errors.append("--set \(key) 不支持的点号键（支持：颜色 .light/.dark、headingFontSizes.<1-6>、roleFonts.<角色>.<family|size|weight>、font.<family|size|weight>、style.<样式字段>）")
                }
            }
            return
        }
        if parts.count == 3 {
            let role = parts[1]
            let leaf = parts[2]
            switch (kind, head) {
            case (.theme, "roleFonts"):
                if knownRoles.contains(role) && ["family", "size", "weight"].contains(leaf) {
                    var roles = obj[head] as? [String: Any] ?? [:]
                    var font = roles[role] as? [String: Any] ?? [:]
                    if let single = roles[role] as? String, font.isEmpty {
                        font["family"] = single
                    }
                    font[leaf] = value
                    roles[role] = font
                    obj[head] = roles
                } else if ["family", "size", "weight"].contains(leaf) {
                    // 未知角色也原样写入，解析器会告警（宽容）
                    var roles = obj[head] as? [String: Any] ?? [:]
                    var font = roles[role] as? [String: Any] ?? [:]
                    font[leaf] = value
                    roles[role] = font
                    obj[head] = roles
                } else {
                    errors.append("--set \(key) 未知字体属性（只支持 .family/.size/.weight）")
                }
            case (.theme, "font"):
                errors.append("--set \(key) 键非法（font 只支持 .family/.size/.weight 两级）")
            default:
                errors.append("--set \(key) 不支持的三级点号键")
            }
            return
        }
        errors.append("--set \(key) 层级过深（最多 3 级点号键）")
    }

    static let knownRoles: Set<String> = ["title", "heading", "body", "code", "caption", "badge"]

    // MARK: - 合并进用户文件（保留未知键与其它条目）

    /// 把 entry 合并进已有用户文件数据（同 id 替换，否则追加）；保留顶层未知键与其它条目对象
    /// （含其未知键）。existingData == nil → 新建 `{topKey: [entry]}`。
    /// 顶层非法（非对象/数组）或数组含非对象元素 → 返回 errors 且 data 为 nil（拒绝覆盖坏文件）。
    static func mergeIntoFile(
        existingData: Data?,
        topKey: String,
        entry: [String: Any]
    ) -> (data: Data?, errors: [String]) {
        var root: [String: Any] = [:]
        var list: [[String: Any]] = []
        if let existingData {
            let raw = try? JSONSerialization.jsonObject(with: existingData, options: [.fragmentsAllowed])
            guard let raw else {
                return (nil, ["已有用户文件不是合法 JSON，拒绝覆盖（请先修复或删除该文件）"])
            }
            if let dict = raw as? [String: Any] {
                root = dict
                if let arr = dict[topKey] as? [Any] {
                    for item in arr {
                        guard let obj = item as? [String: Any] else {
                            return (nil, ["已有用户文件的 \(topKey) 数组中含有非对象条目，拒绝覆盖"])
                        }
                        list.append(obj)
                    }
                } else if dict[topKey] != nil {
                    return (nil, ["已有用户文件的 \(topKey) 必须是数组，拒绝覆盖"])
                }
            } else if let arr = raw as? [Any] {
                // 旧形态：顶层数组（解析器兼容）
                for item in arr {
                    guard let obj = item as? [String: Any] else {
                        return (nil, ["已有用户文件数组中含有非对象条目，拒绝覆盖"])
                    }
                    list.append(obj)
                }
            } else {
                return (nil, ["已有用户文件顶层必须是对象或数组，拒绝覆盖"])
            }
        }
        let entryID = (entry["id"] as? String) ?? ""
        var replaced = false
        for idx in list.indices {
            if let existingID = list[idx]["id"] as? String, existingID == entryID {
                list[idx] = entry
                replaced = true
                break
            }
        }
        if !replaced { list.append(entry) }
        root[topKey] = list
        let output: Any = existingData == nil ? ([topKey: list] as [String: Any]) : root
        do {
            let data = try JSONSerialization.data(
                withJSONObject: output,
                options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
            )
            return (data, [])
        } catch {
            return (nil, ["序列化用户文件失败：\(error.localizedDescription)"])
        }
    }

    // MARK: - 告警分类（errors / warnings）

    /// 硬 errors 子串（按共享解析器与 merge 的既有文案）：
    /// - 解析器链级：非法 JSON / 顶层必须是 / 无法解析的条目 / 缺少 id / id 重复 / parent 成环 /
    ///   的 parent（ / 解析中断；
    /// - 合并级：色值非法（`xxx.light 色值非法`）、buttonStyle 未知；
    /// - 读取级：`无法读取`。
    /// 多候选 parents 首选不可用但后备可用 → 仍是 `的 parent（` 文案，但解析器只对
    /// 「全部候选不可用」发该告警（primary 缺失且无可用后备），因此归 errors 符合契约。
    static let errorSubstrings: [String] = [
        invalidJSONMessage,
        "顶层必须是",
        "无法解析的条目",
        "缺少 id",
        "id 重复",
        "parent 成环",
        "的 parent（",
        "解析中断",
        "色值非法",
        "buttonStyle 未知",
        "无法读取",
        "拒绝覆盖"
    ]

    /// 把解析告警分为硬 errors 与宽容 warnings。
    static func classify(kind: Kind, warnings: [String]) -> (errors: [String], warnings: [String]) {
        var errors: [String] = []
        var soft: [String] = []
        for item in warnings {
            if errorSubstrings.contains(where: { item.contains($0) }) {
                errors.append(item)
            } else {
                soft.append(item)
            }
        }
        return (errors, soft)
    }

    // MARK: - 模板对象（exampleJSON 可照抄模板）

    /// 解析 `InputBubbleThemeCatalog.exampleJSON()` / `InputBubbleStyleCatalog.exampleJSON()`
    /// 为字典（含 `_readme` 与 `themes`/`styles`）。解析失败返回 [:]（exampleJSON 自洽由测试守护）。
    static func templateObject(kind: Kind) -> [String: Any] {
        let raw = MainActor.assumeIsolated {
            kind == .theme ? InputBubbleThemeCatalog.exampleJSON() : InputBubbleStyleCatalog.exampleJSON()
        }
        guard let data = raw.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return [:] }
        return obj
    }

    /// 模板中的示例条目数组。
    static func templateEntries(kind: Kind) -> [[String: Any]] {
        templateObject(kind: kind)[topKey(kind)] as? [[String: Any]] ?? []
    }
}
