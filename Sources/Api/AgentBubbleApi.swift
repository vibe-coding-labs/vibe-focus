import Foundation
#if canImport(Glibc)
import Glibc
#elseif canImport(Darwin)
import Darwin
#endif

// Sources/Api/AgentBubbleApi.swift — 气泡主题/样式「列表 · 校验 · 导出 · 自建」纯逻辑能力层
// （T3，2027-01-02）。
//
// 定位：HTTP API（ClaudeHookServer+API 的 /api/v1/bubble/*）与 MCP 工具
// （MCPProtocol vibefocus_bubble_*）共用同一套能力实现——单一事实源，输出形状
// 与既有 CLI 本地 bubble 子命令逐字一致（CLI 侧后续统一委托到本层）。
// 本文件只依赖 Foundation + @MainActor 目录类型（InputBubbleThemeCatalog /
// InputBubbleStyleCatalog / InputBubbleSpecReport / InputBubbleSpecAuthoring /
// InputBubbleThemeContrast），不 import AppKit/Carbon/ApplicationServices，
// 可被 Linux 纯逻辑通道（Tests/Linux/pure_logic_files.txt）直接编译。
//
// 请求体契约（HTTP POST body，与 MCP 工具参数 1:1，见 AgentBubbleRequestDecoder）：
// - record：提交的文档/条目（三态宽容：单对象 / {themes|styles:[单元素]} / [单元素]）；
//   无显式 record 键时，validate 取整个 body 为文档、export/create 取除控制键外的剩余键。
// - id / name / from / sets：create、export 的控制参数（对应 CLI --id/--name/--from/--set）。
// - report：export 专用（对应 CLI report 布尔输出）。
// 业务失败（payload.errors 非空）→ HTTP 400 + code "validation_failed"；
// 参数形态非法 → HTTP 400 + code "bad_request"；成功 → 200 + code "ok"。

@MainActor
enum AgentBubbleApi {

    // MARK: - 路径/字段辅助

    static func userFilePath(kind: InputBubbleSpecAuthoring.Kind, home: String) -> String {
        kind == .theme
            ? InputBubbleThemeFiles.themesPath(home: home)
            : InputBubbleStyleFiles.stylesPath(home: home)
    }

    static func existingEntryExists(existingData: Data?, topKey: String, id: String) -> Bool {
        guard let existingData,
              let raw = try? JSONSerialization.jsonObject(with: existingData) else { return false }
        let list: [Any]
        if let dict = raw as? [String: Any] {
            list = dict[topKey] as? [Any] ?? []
        } else if let arr = raw as? [Any] {
            list = arr
        } else {
            return false
        }
        return list.contains { ($0 as? [String: Any])?["id"] as? String == id }
    }

    /// 原子写用户文件：同目录临时文件（0600）→ replaceItemAt（失败回退 POSIX rename）；
    /// 最终 0600 复核。与 CLI create/export 共用同一实现。
    static func atomicWriteUserFile(data: Data, to path: String) -> String? {
        let fm = FileManager.default
        let dir = (path as NSString).deletingLastPathComponent
        do {
            try fm.createDirectory(atPath: dir, withIntermediateDirectories: true,
                                   attributes: [.posixPermissions: 0o700])
        } catch {
            return "无法创建目录（\(dir)）：\(error.localizedDescription)"
        }
        let tmpPath = path + ".tmp.\(ProcessInfo.processInfo.processIdentifier).\(UUID().uuidString)"
        guard fm.createFile(atPath: tmpPath, contents: data,
                            attributes: [.posixPermissions: 0o600]) else {
            return "无法写入临时文件（\(tmpPath)）"
        }
        #if os(Linux)
        if rename(tmpPath, path) != 0 {
            try? fm.removeItem(atPath: tmpPath)
            return "原子替换失败（\(path)）：\(String(cString: strerror(errno)))"
        }
        #else
        do {
            _ = try fm.replaceItemAt(URL(fileURLWithPath: path), withItemAt: URL(fileURLWithPath: tmpPath))
        } catch {
            if rename(tmpPath, path) != 0 {
                try? fm.removeItem(atPath: tmpPath)
                return "原子替换失败（\(path)）：\(error.localizedDescription)"
            }
        }
        #endif
        do {
            try fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: path)
        } catch {
            return "设置文件权限 0600 失败（\(path)）：\(error.localizedDescription)"
        }
        return nil
    }

    static func failurePayload(
        kind: InputBubbleSpecAuthoring.Kind,
        messages: [String],
        warnings: [String] = [],
        path: String? = nil,
        id: String? = nil
    ) -> [String: Any] {
        var payload: [String: Any] = [
            "ok": false, "kind": kind.rawValue,
            "errors": messages, "warnings": warnings, "exitCode": 6
        ]
        if let path { payload["path"] = path }
        if let id { payload["id"] = id }
        return payload
    }

    static func validateFailurePayload(
        kind: InputBubbleSpecAuthoring.Kind,
        source: String,
        path: String?,
        message: String
    ) -> [String: Any] {
        var payload: [String: Any] = [
            "ok": false, "kind": kind.rawValue, "source": source,
            "count": 0, "entries": [String](), "errors": [message],
            "warnings": [String](), "exitCode": 6
        ]
        if let path { payload["path"] = path }
        return payload
    }

    // MARK: - 列表（用户文件直读；不写盘）

    static func listThemes(home: String) -> [String: Any] {
        let result = InputBubbleThemeCatalog.parseUserThemesFile(home: home)
        var rows: [[String: Any]] = InputBubbleThemeCatalog.builtins.map {
            ["id": $0.id, "name": $0.name, "builtin": true,
             "quality": InputBubbleThemeContrast.qualityRow(for: $0)]
        }
        for id in result.themes.keys.sorted() {
            guard let theme = result.themes[id] else { continue }
            rows.append(["id": theme.id, "name": theme.name, "builtin": false,
                         "parent": theme.baseID,
                         "quality": InputBubbleThemeContrast.qualityRow(for: theme)])
        }
        var payload: [String: Any] = [
            "count": rows.count, "themes": rows,
            "fields": InputBubbleSpecFieldCatalog.themeFields,
            "spec": InputBubbleSpecReport.fieldSchema(kind: .theme)
        ]
        if !result.warnings.isEmpty { payload["warnings"] = result.warnings }
        return payload
    }

    static func listStyles(home: String) -> [String: Any] {
        let result = InputBubbleStyleCatalog.parseUserStylesFile(home: home)
        var rows: [[String: Any]] = InputBubbleStyleCatalog.builtins.map {
            ["id": $0.id, "name": $0.name, "builtin": true]
        }
        for id in result.styles.keys.sorted() {
            guard let style = result.styles[id] else { continue }
            rows.append(["id": style.id, "name": style.name, "builtin": false,
                         "parent": style.baseID])
        }
        var payload: [String: Any] = [
            "count": rows.count, "styles": rows,
            "fields": InputBubbleSpecFieldCatalog.styleFields,
            "spec": InputBubbleSpecReport.fieldSchema(kind: .style)
        ]
        if !result.warnings.isEmpty { payload["warnings"] = result.warnings }
        return payload
    }

    // MARK: - 模板（T4：与 CLI `bubble theme|style template` 同源）

    /// 完整模板 JSON（{_readme, themes:[3 示例]} / {_readme, styles:[2 示例]}），
    /// 与本地 CLI 输出同构，三通道（CLI/HTTP/MCP）共用 InputBubbleSpecAuthoring.templateObject。
    static func template(kind: InputBubbleSpecAuthoring.Kind) -> [String: Any] {
        InputBubbleSpecAuthoring.templateObject(kind: kind)
    }

    // MARK: - 校验（record 或用户文件）

    /// 校验一份文档（HTTP record 与 CLI --file|--stdin 共用）。source 标注来源。
    static func validate(
        kind: InputBubbleSpecAuthoring.Kind,
        source: String,
        data: Data,
        home: String,
        pathShown: String? = nil
    ) -> [String: Any] {
        let rawWarnings: [String]
        let ids: [String]
        var themeAudits: [[String: Any]] = []
        var contrastWarnings: [String] = []
        if kind == .theme {
            let result = InputBubbleThemeCatalog.parseUserThemes(data: data, home: home)
            rawWarnings = result.warnings
            ids = result.themes.keys.sorted()
            themeAudits = InputBubbleThemeContrast.auditAll(Array(result.themes.values))
            contrastWarnings = themeAudits.flatMap { InputBubbleThemeContrast.lowContrastWarnings(for: $0) }
        } else {
            let result = InputBubbleStyleCatalog.parseUserStyles(data: data)
            rawWarnings = result.warnings
            ids = result.styles.keys.sorted()
        }
        let split = InputBubbleSpecAuthoring.classify(kind: kind, warnings: rawWarnings + contrastWarnings)
        let code = split.errors.isEmpty ? 0 : 6
        var payload: [String: Any] = [
            "ok": split.errors.isEmpty, "kind": kind.rawValue, "source": source,
            "count": ids.count, "entries": ids,
            "errors": split.errors, "warnings": split.warnings, "exitCode": Int(code)
        ]
        if kind == .theme {
            payload["contrast"] = themeAudits
            payload["contrastWarnings"] = contrastWarnings
        }
        if let pathShown { payload["path"] = pathShown }
        return payload
    }

    /// 校验用户文件（CLI 无参 validate 与 HTTP 省略 record 时共用）。
    /// 文件不存在 → 空集、ok、零告警。
    static func validateUserFile(
        kind: InputBubbleSpecAuthoring.Kind,
        source: String,
        home: String
    ) -> [String: Any] {
        let userPath = userFilePath(kind: kind, home: home)
        guard FileManager.default.fileExists(atPath: userPath) else {
            return [
                "ok": true, "kind": kind.rawValue, "source": source, "path": userPath,
                "count": 0, "entries": [String](), "errors": [String](),
                "warnings": [String](), "exitCode": 0
            ]
        }
        do {
            let data = try Data(contentsOf: URL(fileURLWithPath: userPath))
            return validate(kind: kind, source: source, data: data, home: home, pathShown: userPath)
        } catch {
            return validateFailurePayload(kind: kind, source: source, path: userPath,
                                          message: "文件无法读取（\(userPath)）：\(error.localizedDescription)")
        }
    }

    // MARK: - 导出（当前解析结果 / record 合并结果 / id）

    /// 导出：recordData 非空时按条目解析并合入用户文件模拟（不落盘）后 resolve；
    /// 否则按 id 或当前生效值返回（含 theme contrast 段）。
    static func export(
        kind: InputBubbleSpecAuthoring.Kind,
        id: String?,
        recordData: Data?,
        report: Bool,
        home: String
    ) -> [String: Any] {
        let homeWarningsRaw: [String]
        if kind == .theme {
            homeWarningsRaw = InputBubbleThemeCatalog.reloadUserThemes(home: home)
        } else {
            homeWarningsRaw = InputBubbleStyleCatalog.reloadUserStyles(home: home)
        }
        var rawWarnings = homeWarningsRaw
        var extraWarnings: [String] = []
        var resolvedOverride: Any?
        var effectiveOverride: Any?
        if let recordData {
            let parsed = InputBubbleSpecAuthoring.parseEntryObject(kind: kind, data: recordData)
            guard let entry = parsed.object else {
                return failurePayload(kind: kind, messages: [parsed.error ?? "条目无法解析"])
            }
            let userPath = userFilePath(kind: kind, home: home)
            var existing: Data?
            if FileManager.default.fileExists(atPath: userPath) {
                existing = try? Data(contentsOf: URL(fileURLWithPath: userPath))
            }
            let merged = InputBubbleSpecAuthoring.mergeIntoFile(
                existingData: existing, topKey: InputBubbleSpecAuthoring.topKey(kind), entry: entry)
            guard let mergedData = merged.data else {
                return failurePayload(kind: kind, messages: merged.errors)
            }
            let entryID = (entry["id"] as? String) ?? id ?? ""
            if kind == .theme {
                let r = InputBubbleThemeCatalog.parseUserThemes(data: mergedData, home: home)
                rawWarnings = r.warnings
                if let spec = r.themes[entryID] {
                    resolvedOverride = InputBubbleSpecReport.themeEntry(spec, home: home, rawData: mergedData)
                }
            } else {
                let r = InputBubbleStyleCatalog.parseUserStyles(data: mergedData)
                rawWarnings = r.warnings
                if let spec = r.styles[entryID] {
                    let obj = InputBubbleSpecReport.styleEntry(spec)
                    resolvedOverride = obj
                    effectiveOverride = obj
                }
            }
        } else if let id {
            let exists: Bool
            if kind == .theme {
                exists = InputBubbleThemeCatalog.builtinsByID[id] != nil
                    || InputBubbleThemeCatalog.userThemes[id] != nil
            } else {
                exists = InputBubbleStyleCatalog.builtinsByID[id] != nil
                    || InputBubbleStyleCatalog.userStyles[id] != nil
            }
            if !exists {
                extraWarnings.append("id（\(id)）不存在，回落默认\(kind == .theme ? "主题" : "样式")")
            }
        }
        var mergedWarnings = rawWarnings + extraWarnings
        var presetContrast: [String: Any]?
        if kind == .theme {
            let entry: [String: Any]?
            if let resolvedOverride = resolvedOverride as? [String: Any] {
                entry = resolvedOverride
            } else {
                let theme = InputBubbleThemeCatalog.activeTheme(id: id ?? InputBubblePreferences.themeID)
                entry = InputBubbleSpecReport.themeEntry(theme, home: home)
            }
            if let entry, let contrast = InputBubbleThemeContrast.audit(themeEntry: entry) {
                presetContrast = contrast
                mergedWarnings.append(contentsOf: InputBubbleThemeContrast.lowContrastWarnings(for: contrast))
            }
        }
        let split = InputBubbleSpecAuthoring.classify(kind: kind, warnings: mergedWarnings)
        var payload = InputBubbleSpecReport.exportPayload(
            kind: kind, home: home, id: id,
            resolvedOverride: resolvedOverride, effectiveOverride: effectiveOverride,
            warnings: split.warnings, errors: split.errors)
        if report {
            payload["report"] = true
            if kind == .theme {
                if let presetContrast {
                    payload["contrast"] = presetContrast
                } else if payload["contrast"] == nil {
                    payload["contrast"] = [String: Any]()
                }
            } else {
                payload["notice"] = "bubble style report 仅支持 theme；样式无颜色对比度审计"
            }
        }
        return payload
    }

    // MARK: - 自建（create：构建文档 → 合并 → 解析校验 → 原子写 0600 → 重载缓存）

    struct CreateResult {
        let statusCode: Int
        let payload: [String: Any]
    }

    static func create(
        kind: InputBubbleSpecAuthoring.Kind,
        id: String?,
        name: String?,
        from: String?,
        sets: [String],
        recordData: Data?,
        home: String
    ) -> CreateResult {
        var baseObject: [String: Any]?
        if let recordData {
            let parsed = InputBubbleSpecAuthoring.parseEntryObject(kind: kind, data: recordData)
            guard let object = parsed.object else {
                return CreateResult(statusCode: 400, payload: failurePayload(
                    kind: kind, messages: [parsed.error ?? "条目无法解析"]))
            }
            baseObject = object
        }
        let rawID: String
        if let id {
            rawID = id
        } else if let baseID = baseObject?["id"] as? String {
            rawID = baseID
        } else {
            rawID = ""
        }
        let trimmedID = rawID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedID.isEmpty else {
            return CreateResult(statusCode: 400, payload: failurePayload(
                kind: kind, messages: ["缺少 id（用 id 参数指定，或在 record 条目内写 id）"]))
        }
        let built = InputBubbleSpecAuthoring.buildDocument(
            kind: kind, id: trimmedID, name: name, from: from, sets: sets,
            baseObject: baseObject, home: home)
        if !built.errors.isEmpty {
            return CreateResult(statusCode: 400, payload: failurePayload(
                kind: kind, messages: built.errors, warnings: built.warnings, id: trimmedID))
        }
        let path = userFilePath(kind: kind, home: home)
        let fm = FileManager.default
        var existing: Data?
        if fm.fileExists(atPath: path) {
            do {
                existing = try Data(contentsOf: URL(fileURLWithPath: path))
            } catch {
                return CreateResult(statusCode: 400, payload: failurePayload(
                    kind: kind,
                    messages: ["用户文件无法读取（\(path)）：\(error.localizedDescription)"],
                    path: path, id: trimmedID))
            }
        }
        let topKey = InputBubbleSpecAuthoring.topKey(kind)
        let action = existingEntryExists(existingData: existing, topKey: topKey, id: trimmedID)
            ? "updated" : "created"
        let merged = InputBubbleSpecAuthoring.mergeIntoFile(
            existingData: existing, topKey: topKey, entry: built.object)
        guard let mergedData = merged.data else {
            return CreateResult(statusCode: 400, payload: failurePayload(
                kind: kind, messages: merged.errors, path: path, id: trimmedID))
        }
        var rawWarnings: [String]
        var resolved: Any = NSNull()
        if kind == .theme {
            let r = InputBubbleThemeCatalog.parseUserThemes(data: mergedData, home: home)
            rawWarnings = r.warnings
            if let spec = r.themes[trimmedID] {
                resolved = InputBubbleSpecReport.themeEntry(spec, home: home, rawData: mergedData)
            }
        } else {
            let r = InputBubbleStyleCatalog.parseUserStyles(data: mergedData)
            rawWarnings = r.warnings
            if let spec = r.styles[trimmedID] {
                resolved = InputBubbleSpecReport.styleEntry(spec)
            }
        }
        let split = InputBubbleSpecAuthoring.classify(kind: kind, warnings: built.warnings + rawWarnings)
        if !split.errors.isEmpty {
            var payload: [String: Any] = [
                "ok": false, "kind": kind.rawValue, "path": path, "id": trimmedID,
                "errors": split.errors, "warnings": split.warnings, "exitCode": 6
            ]
            payload["resolved"] = NSNull()
            return CreateResult(statusCode: 400, payload: payload)
        }
        if let writeError = atomicWriteUserFile(data: mergedData, to: path) {
            return CreateResult(statusCode: 400, payload: failurePayload(
                kind: kind, messages: [writeError], path: path, id: trimmedID))
        }
        if kind == .theme {
            _ = InputBubbleThemeCatalog.reloadUserThemes(home: home)
        } else {
            _ = InputBubbleStyleCatalog.reloadUserStyles(home: home)
        }
        return CreateResult(statusCode: 200, payload: [
            "ok": true, "kind": kind.rawValue, "path": path, "id": trimmedID,
            "action": action, "resolved": resolved,
            "warnings": split.warnings, "errors": [String](), "exitCode": 0
        ] as [String: Any])
    }
}

// MARK: - 请求体解码辅助（非 MainActor）

/// HTTP POST /api/v1/bubble/* body 与 MCP 工具参数 → AgentBubbleApi 入参。
/// - record/document 显式键优先（对象或单元素数组均可，形状由 parseEntryObject 宽容校验）；
/// - 无显式键时：validate 以整个 body 为文档；export/create 以去除控制键后的剩余键为条目；
/// - 都不是合法 JSON 容器（标量/字符串等）→ ok=false（调用方回 400 bad_request）。
enum AgentBubbleRequestDecoder {
    static let recordKey = "record"
    static let documentKey = "document"

    /// validate：body 空 → present=false（校验用户文件）；否则按文档解析。
    static func validateRecordData(_ json: [String: Any]) -> (present: Bool, data: Data?, ok: Bool) {
        if json.isEmpty { return (false, nil, true) }
        if let raw = json[recordKey] ?? json[documentKey] {
            return encode(raw)
        }
        return encode(json)
    }

    /// export：控制键 id/report；显式 record/document 优先，否则剩余键为条目。
    static func exportRecordData(_ json: [String: Any]) -> (present: Bool, data: Data?, ok: Bool) {
        if let raw = json[recordKey] ?? json[documentKey] {
            return encode(raw)
        }
        var rest = json
        for key in ["id", "report"] { rest.removeValue(forKey: key) }
        guard !rest.isEmpty else { return (false, nil, true) }
        return encode(rest)
    }

    /// create：控制键 id/name/from/sets；显式 record/document 优先，否则剩余键为底稿。
    static func createRecordData(_ json: [String: Any]) -> (present: Bool, data: Data?, ok: Bool) {
        if let raw = json[recordKey] ?? json[documentKey] {
            return encode(raw)
        }
        var rest = json
        for key in ["id", "name", "from", "sets"] { rest.removeValue(forKey: key) }
        guard !rest.isEmpty else { return (false, nil, true) }
        return encode(rest)
    }

    static func string(_ json: [String: Any], _ key: String) -> (value: String?, ok: Bool) {
        guard let raw = json[key] else { return (nil, true) }
        guard let s = raw as? String else { return (nil, false) }
        let trimmed = s.trimmingCharacters(in: .whitespacesAndNewlines)
        return (trimmed.isEmpty ? nil : trimmed, true)
    }

    static func bool(_ json: [String: Any], _ key: String, defaultValue: Bool = false) -> (value: Bool, ok: Bool) {
        guard let raw = json[key] else { return (defaultValue, true) }
        if let b = raw as? Bool { return (b, true) }
        return (defaultValue, false)
    }

    static func sets(_ json: [String: Any]) -> (value: [String], ok: Bool) {
        guard let raw = json["sets"] else { return ([], true) }
        if let arr = raw as? [String] { return (arr, true) }
        if let arr = raw as? [Any] {
            var out: [String] = []
            for item in arr {
                guard let s = item as? String else { return ([], false) }
                out.append(s)
            }
            return (out, true)
        }
        return ([], false)
    }

    private static func encode(_ raw: Any) -> (present: Bool, data: Data?, ok: Bool) {
        if raw is NSNull { return (false, nil, true) }
        if raw is [String: Any] || raw is [Any] {
            guard JSONSerialization.isValidJSONObject(raw),
                  let data = try? JSONSerialization.data(withJSONObject: raw) else {
                return (true, nil, false)
            }
            return (true, data, true)
        }
        return (true, nil, false)
    }
}
