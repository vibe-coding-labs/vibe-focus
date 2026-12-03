import AppKit
import Foundation

extension SpaceController {

    nonisolated func queryFocusedSpace() -> YabaiSpaceInfo? {
        // P-INST-57: queryFocusedSpace 耗时（runYabai query --spaces --space fork + decode；overlay refreshSpaceIndices P-INST-42 的 focused space 查询，底层 runYabai P-INST-27 已覆盖 fork，此埋点补顶层归因）。
        #if PERF_INSTRUMENT
        let qfsStart = Date()
        defer {
            log("[SpaceController] queryFocusedSpace finished", level: .debug, fields: [
                "durationMs": String(elapsedMilliseconds(since: qfsStart))
            ])
        }
        #endif
        guard let result = runYabai(arguments: ["-m", "query", "--spaces", "--space"]),
              result.exitCode == 0 else {
            return nil
        }
        return decodeSingleOrFirst(YabaiSpaceInfo.self, from: result.stdout)
    }

    /// yabai query focused window（无 window ID 参数 = 系统焦点窗口）。
    /// 返回焦点窗口的 YabaiWindowInfo（id=CGWindowID，pid，app，frame，space，display）。
    /// 非 AX —— 焦点窗口在副屏 Space 时也不阻塞（AX focusedWindow(for:) 同场景阻塞 1.5s，
    /// toggle-00000541 focusedWindowAxMs=1501）。这是 move_to_main 路径绕过 toggle 入口
    /// AX 阻塞的关键（P2 机制变更：toggle 入口用此拿 windowID，move_to_main 改 yabai space move 先行）。
    /// 不缓存：焦点窗口变化快，每次 fork ~30-50ms（未切 space）可接受（替代 AX 1.5s）。
    func queryFocusedWindow() -> YabaiWindowInfo? {
        // P-INST-6: queryFocusedWindow fork 耗时（副屏焦点窗口 ~635ms 是 move_to_main ctx 主因；
        // 总是 fork，无缓存读，但写 windowQueryCache 供后续 queryWindow 命中）。
        let forkStart = Date()
        let result = runYabai(arguments: ["-m", "query", "--windows", "--window"])
        guard let result, result.exitCode == 0 else {
            let durationMs = elapsedMilliseconds(since: forkStart)
            // 区分预期失败和异常失败：
            // - "could not retrieve window details" = 无焦点窗口，正常场景（如用户点击桌面），降级为 debug
            // - 其他错误 = 需要关注的异常，保持 warn
            let stderr = result?.stderr.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if YabaiErrorClassifier.classify(stderr: stderr) == .noFocusedWindow {
                // 预期失败：无焦点窗口（如用户点击桌面、所有窗口最小化）
                log("[SpaceController] queryFocusedWindow: no focused window (expected)", level: .debug, fields: [
                    "durationMs": String(durationMs)
                ])
            } else {
                // 异常失败：其他错误（如 yabai 崩溃、权限问题）
                log("[SpaceController] queryFocusedWindow failed with unexpected error", level: .warn, fields: [
                    "durationMs": String(durationMs),
                    "stderr": stderr.isEmpty ? "-" : stderr
                ])
            }
            return nil
        }
        let info = decodeSingleOrFirst(YabaiWindowInfo.self, from: result.stdout)
        // 写 windowQueryCache：toggle 入口已 fork 拿焦点窗口，后续 captureSpaceContext / moveWindow
        // 的 queryWindow(同 windowID) 缓存命中省 fork（移动前窗口 space/display/floating 一致）。
        // 缓存 windowID 由 has-focus 窗口的 id 决定，与 toggle 入口 resolvedWindowID 一致。
        if let info, let winID = info.id, let windowID = UInt32(exactly: winID) {
            withStateLock { windowQueryCache[windowID] = (result: info, cachedAt: Date()) }
        }
        log("[SpaceController] queryFocusedWindow", fields: [
            "durationMs": String(elapsedMilliseconds(since: forkStart)),
            "cacheHit": "false",
            "found": String(info != nil)
        ])
        return info
    }

    func querySpaces(caller: String = #function, ignoreCache: Bool = false) -> [YabaiSpaceInfo]? {
        // P-INST-15: querySpaces cacheHit + durationMs（高频调用，cache hit 用 debug 减少噪音）。
        let qsStart = Date()
        // 1. 检查缓存（ignoreCache：等到位轮询场景消费——space 切回命令刚发出时缓存
        //    还是切前状态，读缓存会让轮询恒假白转到超时）
        // B327：缓存读经 stateLock 快照（B314 起 fork 段下放 WindowWorkExecutor，
        // 与主线程读并发）；fork/decode 全部留锁外。
        if !ignoreCache, let cached = withStateLock({ spacesQueryCache }), !isCacheExpired(cached.cachedAt) {
            log("[SpaceController] querySpaces cache hit", level: .debug, fields: [
                "caller": caller,
                "durationMs": String(elapsedMilliseconds(since: qsStart)),
                "cacheHit": "true"
            ])
            return cached.result
        }

        let startedAt = Date()
        guard let result = runYabai(arguments: ["-m", "query", "--spaces"]),
              result.exitCode == 0 else {
            log(
                "[SpaceController] querySpaces failed",
                level: .warn,
                fields: [
                    "caller": caller,
                    "durationMs": String(elapsedMilliseconds(since: startedAt))
                ]
            )
            // 失败不写缓存：把"yabai 暂时不可用"缓存 2s 会让后续调用方把瞬时故障
            // 当成"无 space 信息"走错误分支（负缓存 bug，2026-09-01 修复）
            return nil
        }
        let spaces = decodeArray(YabaiSpaceInfo.self, from: result.stdout)
        if spaces == nil, !result.stdout.isEmpty {
            log(
                "[SpaceController] querySpaces decode failed",
                level: .warn,
                fields: [
                    "caller": caller,
                    "stdoutLen": String(result.stdout.count),
                    "durationMs": String(elapsedMilliseconds(since: startedAt))
                ]
            )
        }
        // 仅缓存成功解码的结果（decode 失败同样不缓存，见上）
        if let spaces {
            withStateLock { spacesQueryCache = (result: spaces, cachedAt: Date()) }
        }
        log("[SpaceController] querySpaces fork", fields: [
            "caller": caller,
            "durationMs": String(elapsedMilliseconds(since: qsStart)),
            "cacheHit": "false",
            "spacesCount": String(spaces?.count ?? 0)
        ])
        return spaces
    }

    /// - Parameter ignoreCache: true 时跳过缓存读（仍回写缓存）——等到位轮询场景消费：
    ///   float 脱管后缓存里是脱管前的旧 is-floating，读缓存恒假会让轮询白转到超时。
    nonisolated func queryWindow(windowID: UInt32, ignoreCache: Bool = false) -> YabaiWindowInfo? {
        // P-INST-6: queryWindow fork 耗时 + cacheHit（toggle 入口 queryFocusedWindow 预填缓存，命中应 ~0ms）。
        let qwStart = Date()
        // 1. 检查缓存（B327：读经 stateLock 快照；grid 链下放后与主线程 toggle 入口并发）
        if !ignoreCache, let cached = withStateLock({ windowQueryCache[windowID] }), !isCacheExpired(cached.cachedAt) {
            log("[SpaceController] queryWindow cache hit", fields: [
                "windowID": String(windowID),
                "durationMs": String(elapsedMilliseconds(since: qwStart)),
                "cacheHit": "true"
            ])
            return cached.result
        }

        // 2. 直接查询
        let directResult = runYabai(arguments: ["-m", "query", "--windows", "--window", "\(windowID)"])
        if let directResult, directResult.exitCode == 0 {
            let info = decodeSingleOrFirst(YabaiWindowInfo.self, from: directResult.stdout)
            if info != nil {
                withStateLock { windowQueryCache[windowID] = (result: info, cachedAt: Date()) }
                log("[SpaceController] queryWindow direct", fields: [
                    "windowID": String(windowID),
                    "durationMs": String(elapsedMilliseconds(since: qwStart)),
                    "cacheHit": "false"
                ])
                return info
            }
        }

        // 直接查询失败，记录诊断并尝试 fallback
        // "could not locate window" = 窗口 ID 无效（窗口已关闭），预期场景，降级为 debug
        let stderr = directResult?.stderr ?? ""
        if YabaiErrorClassifier.classify(stderr: stderr) == .windowNotFound {
            log("[queryWindow] window not found (expected, window may have closed)", level: .debug, fields: [
                "windowID": String(windowID)
            ])
        } else {
            log("[queryWindow] direct query failed, trying all-windows fallback", level: .debug, fields: [
                "windowID": String(windowID),
                "stderr": stderr.isEmpty ? "-" : stderr
            ])
        }

        guard let allResult = runYabai(arguments: ["-m", "query", "--windows"]),
              allResult.exitCode == 0 else {
            log("[queryWindow] all-windows fallback also failed", level: .warn, fields: ["windowID": String(windowID)])
            // 命令失败不缓存（负缓存 bug 修复）；全量扫描成功但无此窗口的真负结果照常缓存
            return nil
        }
        let allWindows = decodeArray(YabaiWindowInfo.self, from: allResult.stdout) ?? []
        let match = allWindows.first { $0.id == Int(windowID) }
        log(
            "[queryWindow] fallback result",
            level: .debug,
            fields: [
                "windowID": String(windowID),
                "found": String(match != nil),
                "space": String(describing: match?.space),
                "display": String(describing: match?.display),
                "totalWindows": String(allWindows.count),
                "durationMs": String(elapsedMilliseconds(since: qwStart)),
                "cacheHit": "false"
            ]
        )
        withStateLock { windowQueryCache[windowID] = (result: match, cachedAt: Date()) }
        return match
    }

    /// Pure logic for visibleSpaceIndex — extracted for testability.
    static func resolveVisibleSpaceIndex(displayIndex: Int?, spaces: [YabaiSpaceInfo]?) -> SpaceIdentifier? {
        guard let displayIndex else { return nil }
        return spaces?.first(where: { $0.display == displayIndex && $0.isVisible == true })?.index.map { .yabai($0) }
    }

    nonisolated func visibleSpaceIndex(forDisplayIndex displayIndex: Int?, spaces: [YabaiSpaceInfo]? = nil, ignoreCache: Bool = false) -> SpaceIdentifier? {
        let resolvedSpaces = spaces ?? querySpaces(ignoreCache: ignoreCache)
        return Self.resolveVisibleSpaceIndex(displayIndex: displayIndex, spaces: resolvedSpaces)
    }

    /// restore 目标的 fresh space 拓扑（RestoreSpaceChanneling）。
    /// 恒 ignoreCache：restore 预切回决策绝不能读 2s 缓存——用户可能刚切走源屏
    /// space，缓存里仍是旧可见值，会误判 notNeeded 跳过切回（落错工作区根因之一）。
    nonisolated func querySpaceTopology() -> RestoreSpaceTopology {
        guard let spaces = querySpaces(caller: "restoreTopology", ignoreCache: true) else {
            log("[SpaceController] restore topology query failed (fresh)", level: .warn, fields: [
                "durationBudget": "restore"
            ])
            return .unavailable
        }
        return .available(spaces)
    }

    /// Quartz frame → yabai display（record.sourceYabaiDisp 漂移校验）。
    /// 几何归属唯一实现仍归 WindowManager.displayContext（Cocoa 变换 + 精确匹配表），
    /// 这里只做转发，避免第二套“猜屏”逻辑。
    func sourceDisplayForFrame(_ frame: CGRect) -> Int? {
        WindowManager.shared.displayContext(for: frame).yabaiIndex
    }

    /// 窗口当前实际所属 space（move 后落位校验）。
    /// 恒 ignoreCache：win 窗 query 缓存里是 move 前的旧 space，读缓存会让校验恒错。
    nonisolated func windowSpaceIndex(windowID: UInt32) -> Int? {
        queryWindow(windowID: windowID, ignoreCache: true)?.space
    }

    func currentSpaceIndex() -> Int? {
        refreshAvailabilityIfNeeded()
        guard isEnabled, let space = queryFocusedSpace() else {
            return nil
        }
        return space.index
    }

    /// 焦点所在 display 的 yabai 索引（restore 视角守卫的「焦点换屏」判据数据源）。
    /// 跨屏 restore 后键盘焦点自然跟随窗口到目标屏——守卫必须区分「焦点换屏」（正常
    /// 跟随，不纠正）与「同屏 space 被拖走」（真漂移，需切回），2026-09-30 实证：
    /// 跨屏 restore 被误判漂移 → focusSpace 把用户从副屏窗拽回主屏摔进 ZCode。
    func focusedDisplayIndex() -> Int? {
        refreshAvailabilityIfNeeded()
        guard isEnabled, let space = queryFocusedSpace() else {
            return nil
        }
        return space.display
    }

    /// yabai displays 全量查询（index + frame，frame 为 Quartz TopLeft 全局坐标）。
    /// Minimap「NSScreen ↔ yabai 显示器」几何精确匹配的数据源——禁止用 NSScreen
    /// 顺序猜 yabai 索引（两块同尺寸副屏排序反转即挂错胶囊/切错屏，2026-09-08 用户实测）。
    func queryDisplays(caller: String = #function) -> [YabaiDisplayInfo]? {
        guard let result = runYabai(arguments: ["-m", "query", "--displays"]),
              result.exitCode == 0 else {
            log("[SpaceController] queryDisplays failed", level: .warn, fields: ["caller": caller])
            return nil
        }
        return decodeArray(YabaiDisplayInfo.self, from: result.stdout)
    }

    /// yabai 全量窗口查询（跨屏跨 Space 全可见，含最小化）。
    /// 会话恢复捕获的数据骨架（CGWindowList isOnScreen 只见当前可见 Space，
    /// 其它屏/其它工作区全漏拍——2026-09-13 会话恢复 v2 根因）。
    func queryAllWindows(caller: String = #function) -> [YabaiWindowInfo]? {
        guard let result = runYabai(arguments: ["-m", "query", "--windows"]),
              result.exitCode == 0 else {
            log("[SpaceController] queryAllWindows failed", level: .warn, fields: ["caller": caller])
            return nil
        }
        let windows = decodeArray(YabaiWindowInfo.self, from: result.stdout)
        if windows == nil, !result.stdout.isEmpty {
            log("[SpaceController] queryAllWindows decode failed", level: .warn, fields: [
                "caller": caller, "stdoutLen": String(result.stdout.count)
            ])
        }
        return windows
    }

    // MARK: - 显示器索引精确解析（几何匹配 + 短缓存；热路径唯一入口）

    /// 重建几何匹配表；yabai 不可用返回 nil（调用方回退猜序版）。
    private func rebuildDisplayMatchTable() -> DisplayMatchTable? {
        let displays = queryDisplays(caller: "displayMatchTable")
        let screens = NSScreen.screens
        guard let displays, !displays.isEmpty, !screens.isEmpty else { return nil }
        let mainHeight = ScreenGeometry(cocoaFrames: screens.map { $0.frame }).primaryHeight
        let match = CoordinateKit.matchYabaiDisplayIndices(
            cocoaFrames: screens.map(\.frame),
            mainHeight: mainHeight,
            yabaiIndices: displays.compactMap(\.index),
            yabaiQuartzFrames: displays.compactMap { info in
                info.frame.map { CGRect(x: $0.x, y: $0.y, width: $0.w, height: $0.h) }
            }
        )
        guard !match.isEmpty else { return nil }
        var indexByCG: [CGDirectDisplayID: Int] = [:]
        var cgByYabai: [Int: CGDirectDisplayID] = [:]
        for (screenIndex, screen) in screens.enumerated() {
            guard let cgID = CoordinateKit.cgDisplayID(for: screen), let yabai = match[screenIndex] else { continue }
            indexByCG[cgID] = yabai
            cgByYabai[yabai] = cgID
        }
        return DisplayMatchTable(mappedAt: Date(), yabaiIndexByCGDisplayID: indexByCG, cgDisplayIDByYabaiIndex: cgByYabai)
    }

    /// NSScreen → yabai display index（几何精确，1s 缓存；yabai 不可用/表缺该屏回退猜序版）。
    /// 热路径（restore 预切回 / move sourceVisibleFrame / toggle 路由 / 网格投递）一律经此，
    /// 禁止直接消费 CoordinateKit.yabaiDisplayIndex(for:) 猜序版。
    /// B327：表读写收 stateLock；rebuild（真 fork + NSScreen 读）留锁外——先锁内快照判过期，
    /// 锁外重建后锁内写回。并发双 rebuild 只是重复一次 fork，写回后取值与单线程语义一致。
    /// B374：写回带代际校验——rebuild 期间若发生拓扑失效（displayMatchEpoch 递增），
    /// 陈旧表不再写回复活，由下一个读者的过期判定自愈。
    func exactYabaiDisplayIndex(for screen: NSScreen) -> Int? {
        var table = withStateLock { displayMatchTable }
        if table == nil || Date().timeIntervalSince(table!.mappedAt) > 1.0 {
            let rebuildEpoch = withStateLock { displayMatchEpoch }
            table = rebuildDisplayMatchTable()
            withStateLock {
                if displayMatchEpoch == rebuildEpoch { displayMatchTable = table }
            }
        }
        if let table, let yabai = table.yabaiIndexByCGDisplayID[screen.cgDirectDisplayID ?? 0] {
            return yabai
        }
        return CoordinateKit.yabaiDisplayIndex(for: screen)
    }

    /// yabai display index → NSScreen（几何精确，1s 缓存；yabai 不可用回退猜序版）。
    /// B327：同 exactYabaiDisplayIndex 的锁纪律（本方法 nonisolated，restore 链/grid 链
    /// 从 WindowWorkExecutor 队列调用，与主线程 overlay/toggle 路径并发）。
    /// B374：写回同带代际校验。
    nonisolated func exactNSScreen(forYabaiDisplayIndex index: Int) -> NSScreen? {
        var table = withStateLock { displayMatchTable }
        if table == nil || Date().timeIntervalSince(table!.mappedAt) > 1.0 {
            let rebuildEpoch = withStateLock { displayMatchEpoch }
            table = rebuildDisplayMatchTable()
            withStateLock {
                if displayMatchEpoch == rebuildEpoch { displayMatchTable = table }
            }
        }
        if let table, let cgID = table.cgDisplayIDByYabaiIndex[index],
           let screen = CoordinateKit.nsScreen(forCGDisplayID: cgID) {
            return screen
        }
        return CoordinateKit.nsScreen(forYabaiDisplayIndex: index)
    }

    /// 目标 yabai display 之外的任意一块屏（跨屏投递的「泊靠屏」）。
    /// 单屏 / 索引不可得 → nil。TerminalGrid 建窗投递与 SessionRestore 回写共用
    /// 同一选屏口径：跨 display 移动必入目标屏当前可见 space，因此必须先泊到
    /// 另一块屏再写回（同屏移动不触发 display 切换）。
    func parkingScreen(excludingYabaiDisplayIndex index: Int) -> NSScreen? {
        NSScreen.screens.first { exactYabaiDisplayIndex(for: $0) != index }
    }

    /// 拓扑变化（didChangeScreenParameters）即时失效几何匹配表。
    /// B374：同步递增写回代际——在途 rebuild 的锁内写回经代际比对被跳过，
    /// 不会把失效前的陈旧映射复活（详见 SpaceController.displayMatchEpoch 注记）。
    func invalidateDisplayMatchTable() {
        withStateLock {
            displayMatchEpoch += 1
            displayMatchTable = nil
        }
    }
}
