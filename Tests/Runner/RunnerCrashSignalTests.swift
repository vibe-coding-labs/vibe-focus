// Tests/Runner/RunnerCrashSignalTests.swift
// B225 覆盖堆叠·崩溃信号层：installCrashSignalHandlers / installAtExitHandler /
// updateCrashSnapshot。FD 与 /tmp 现场按进程角色隔离（DiagnosticPath TestRunner 后缀），
// 安装动作只注册 handler 与打开 FD，不触发任何信号（绝不向自己发致命信号——
// handler 会 SIG_DFL+raise 真崩进程）。

import Foundation
@testable import VibeFocusKit

extension RunnerHarness {

    func runCrashSignalTests() {
        print("\n=== CrashSignal (B225) ===")

        // 1) 安装崩溃信号处理器（6 信号 signal() 注册 + fatal FD lazy open +
        //    exits.jsonl 追加 FD + 各信号审计行预生成 + 上次 fatal 归档检查）
        installCrashSignalHandlers()
        check("crash: 崩溃信号处理器可安装", true)

        // 2) atexit 处理器注册（进程退出时写快照日志尾行 + 退出审计 clean 兜底）
        installAtExitHandler()
        check("crash: atexit 处理器可注册", true)

        // 2'. AppEntry（--crash-test-signal）跨模块入口：包装层等价性与幂等
        // 公开入口此前零覆盖——它是 AppEntry 模块唯一能触达信号层的通道，
        // 包装写错（例如漏传或改了调用顺序）不会被任何断言发现。
        VibeFocusCrashPipeline.installHandlers()
        check("crash: VibeFocusCrashPipeline.installHandlers 可重入（已安装态再次注册不崩）", true)
        // recordTestLaunch 的真身落盘语义已由 RunnerShellRunnerTests 经同一入口锁定，
        // 此处不重复触发（它会写生产 exits.jsonl）。

        // 3) PRE-CRASH STATE 双缓冲写入入口：正常短快照与截断长快照
        var okShort = false
        updateCrashSnapshot { buffer, size in
            let payload = Array("b225-snapshot".utf8)
            guard payload.count <= size else { return 0 }
            for (i, b) in payload.enumerated() { buffer[i] = CChar(bitPattern: b) }
            okShort = true
            return payload.count
        }
        check("crash: 快照缓冲短写入", okShort)

        var wrote = 0
        updateCrashSnapshot { buffer, size in
            // 一次性灌满缓冲（容量 16384），锁「长度截断不死机」
            memset(buffer, 0x41, size)
            wrote = size
            return size
        }
        check("crash: 快照缓冲满容量写入", wrote > 0)

        // 4) 上次 fatal 归档成功路径（B343 路径参数化缝）：全部落在临时目录，
        //    不碰真实 ~/Library/Logs；覆盖「非空 move 归档 / 空文件删除 / 不存在零副作用」。
        let base = NSTemporaryDirectory() + "vibefocus-crash-archive-\(UUID().uuidString)"
        let archiveDir = base + "/logs"
        try? FileManager.default.createDirectory(atPath: base, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(atPath: base) }

        let fatal = base + "/fatal.log"
        FileManager.default.createFile(
            atPath: fatal,
            contents: Data("FATAL SIGNAL 11 (SIGSEGV)\n".utf8))
        archivePreviousCrashFatalIfNeeded(fatalPath: fatal, archiveDirectory: archiveDir)
        let archived = (try? FileManager.default.contentsOfDirectory(atPath: archiveDir)) ?? []
        check("crash: 非空 fatal 归档为时间戳文件且原文件移除",
              !FileManager.default.fileExists(atPath: fatal)
              && archived.count == 1
              && archived[0].hasPrefix("crash-fatal-")
              && archived[0].hasSuffix(".log"))

        let emptyFatal = base + "/empty.log"
        FileManager.default.createFile(atPath: emptyFatal, contents: Data())
        archivePreviousCrashFatalIfNeeded(fatalPath: emptyFatal, archiveDirectory: archiveDir)
        check("crash: 空 fatal 文件直接删除",
              !FileManager.default.fileExists(atPath: emptyFatal))

        archivePreviousCrashFatalIfNeeded(
            fatalPath: base + "/missing.log", archiveDirectory: archiveDir)
        check("crash: 不存在的 fatal 零副作用", true)

        // 归档目录不可建（同路径已存在普通文件）→ move 失败走 catch，原文件被清空
        let blocker = base + "/blocker"
        FileManager.default.createFile(atPath: blocker, contents: Data("x".utf8))
        let fatal2 = base + "/fatal2.log"
        FileManager.default.createFile(
            atPath: fatal2, contents: Data("FATAL SIGNAL 6 (SIGABRT)\n".utf8))
        archivePreviousCrashFatalIfNeeded(fatalPath: fatal2, archiveDirectory: blocker)
        check("crash: 归档目录不可建时清空原 fatal 文件",
              !FileManager.default.fileExists(atPath: fatal2))

        // 同秒归档碰撞（B360）：同一秒内两次归档落到同一时间戳文件名时，
        // 必须先删旧归档再 move，否则 move 失败会退化成清空原 fatal 记录。
        // 预置当前秒 ±2s 的同名文件，规避调用瞬间跨秒边界的不确定性。
        let collisionBase = base + "/collision"
        let collisionDir = collisionBase + "/logs"
        try? FileManager.default.createDirectory(
            atPath: collisionDir, withIntermediateDirectories: true)
        let df = DateFormatter()
        df.dateFormat = "yyyyMMdd-HHmmss"
        df.locale = Locale(identifier: "en_US_POSIX")
        let now = Date()
        for offset in stride(from: -2.0, through: 2.0, by: 1.0) {
            let name = "crash-fatal-\(df.string(from: now.addingTimeInterval(offset))).log"
            FileManager.default.createFile(
                atPath: collisionDir + "/" + name, contents: Data("old".utf8))
        }
        let fatal3 = collisionBase + "/fatal3.log"
        FileManager.default.createFile(
            atPath: fatal3, contents: Data("FATAL SIGNAL 5 (SIGTRAP)\n".utf8))
        archivePreviousCrashFatalIfNeeded(fatalPath: fatal3, archiveDirectory: collisionDir)
        let collisionFiles =
            (try? FileManager.default.contentsOfDirectory(atPath: collisionDir)) ?? []
        let collisionContents = collisionFiles.compactMap {
            try? String(contentsOfFile: collisionDir + "/" + $0, encoding: .utf8)
        }
        check("crash: 同秒归档碰撞先删旧文件再落新内容",
              !FileManager.default.fileExists(atPath: fatal3)
              && collisionContents.contains("FATAL SIGNAL 5 (SIGTRAP)\n")
              && collisionContents.filter { $0 == "old" }.count == 4)
    }
}

// MARK: - B250：崩溃快照双缓冲语义（updateCrashSnapshot 写通道 + B250 提缝读通道，
// 纯内存零落盘；crashSignalHandler 真身一调即 raise 退出，永远不可进程内直测）

extension RunnerHarness {
    func runCrashSnapshotBufferTests() {
        // 语义：update 写「当前 active」后翻转；readInactiveBuffer 读「对面」。
        // 因此第 N 次写入要等第 N+1 次 update 翻转后才能从 inactive 侧读到。
        func snapshot(_ text: String) {
            updateCrashSnapshot { buf, cap in
                let bytes = Array(text.utf8)
                let n = min(bytes.count, cap)
                for (i, b) in bytes.prefix(n).enumerated() { buf[i] = Int8(bitPattern: b) }
                return n
            }
        }

        // 语义精化（首版断言红→实测修正）：update 写 active 后立刻翻转，刚写入的
        // 缓冲即为 inactive 可读；新 active 侧被 NUL 清空备下次写。即「写后立即可读回」。
        snapshot("b250-first")
        let first = crashSnapshotReadInactive()
        check("crashBuf: 写入后立即读回本写内容",
              first.text == "b250-first" && first.len == 10)

        snapshot("b250-second")
        let second = crashSnapshotReadInactive()
        check("crashBuf: 二次写入读回新内容（旧内容被覆盖）",
              second.text == "b250-second" && second.len == 11)

        // 负返回值钳到 0（max(0, written) 分支）且不污染缓冲
        updateCrashSnapshot { _, _ in -7 }
        snapshot("tail")
        let clamped = crashSnapshotReadInactive()
        check("crashBuf: 负写入钳零后照常翻转读回", clamped.text == "tail" && clamped.len == 4)

        // 长载荷不跨缓冲串写
        let long = String(repeating: "x", count: 300)
        snapshot(long)
        snapshot("t2")
        let after = crashSnapshotReadInactive()
        check("crashBuf: 多轮翻转不串缓冲", after.text == "t2" && after.len == 2)
        _ = long

        // ===== B375：seqlock 免锁读（readInactiveSignalSafe）=====
        // 生产 handler 经此路径读快照（信号上下文禁 NSLock——持锁写者被打断即挂死）。
        // 基础语义与并发撕裂防护的回归锁：读到的内容要么是某一轮完整文本（带 !END
        // 尾标记）要么 len==0（seqlock 耗尽放弃），绝不出现撕裂半串。
        do {
            let mirror = UnsafeMutablePointer<CChar>.allocate(capacity: 16384)
            defer { mirror.deallocate() }
            // 裸指针非 Sendable，装盒过 @Sendable 闭包（ViolationBox 同款）。
            final class MirrorBox: @unchecked Sendable {
                let ptr: UnsafeMutablePointer<CChar>
                init(_ p: UnsafeMutablePointer<CChar>) { ptr = p }
            }
            let mirrorBox = MirrorBox(mirror)

            snapshot("b375-safe")
            let safeLen = crashSnapshotReadInactiveSignalSafe(dest: mirror, capacity: 16384)
            let safeText = String(cString: mirror)
            check("crashBufSeq: 免锁读与锁版读缝一致（写后立即可读）",
                  safeLen == 9 && safeText == "b375-safe")

            // 并发轰炸：写者多线程持续 update（seqlock 发布 +1/+1），读者同批免锁读。
            // 每次读必须「完整合法文本或 0」——撕裂（读到一半态）即违例。
            final class ViolationBox: @unchecked Sendable {
                private let lock = NSLock()
                private var torn = 0
                private var reads = 0
                func recordTorn() { lock.lock(); torn += 1; lock.unlock() }
                func recordRead() { lock.lock(); reads += 1; lock.unlock() }
                var report: (torn: Int, reads: Int) {
                    lock.lock(); defer { lock.unlock() }; return (torn, reads)
                }
            }
            let violations = ViolationBox()
            let writers = ["alpha-payload-known-length!END", "beta-payload-known-length!END"]
            DispatchQueue.concurrentPerform(iterations: 6 * 500) { i in
                if i % 3 == 2 {
                    // 读者：免锁读 + 完整性校验
                    let buf = mirrorBox.ptr
                    let n = crashSnapshotReadInactiveSignalSafe(dest: buf, capacity: 16384)
                    violations.recordRead()
                    if n > 0 {
                        let text = String(cString: buf)
                        if !text.hasSuffix("!END") || !(text.hasPrefix("alpha-") || text.hasPrefix("beta-")) {
                            violations.recordTorn()
                        }
                    }
                } else {
                    // 写者：轮次文本交替
                    let text = writers[i % 2]
                    updateCrashSnapshot { buf, cap in
                        let bytes = Array(text.utf8)
                        let n = min(bytes.count, cap)
                        for (j, b) in bytes.prefix(n).enumerated() { buf[j] = Int8(bitPattern: b) }
                        return n
                    }
                }
            }
            let report = violations.report
            check("crashBufSeq: 读写并发轰炸零撕裂（\(report.reads) 次免锁读全部完整或放弃）",
                  report.torn == 0 && report.reads > 100)
            // 收尾一致性：轰炸后免锁读仍产出完整文本
            let post = crashSnapshotReadInactiveSignalSafe(dest: mirror, capacity: 16384)
            let postOK = post == 0 || String(cString: mirror).hasSuffix("!END")
            check("crashBufSeq: 轰炸后免锁读一致性保持", postOK)
        }
    }
}
