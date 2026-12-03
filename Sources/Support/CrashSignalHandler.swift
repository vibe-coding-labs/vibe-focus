import Foundation
import Darwin
import CSyncPrimitives

// MARK: - 崩溃信号层（signal-safe 记录 + 安装 + 归档）
// 崩溃诊断体系三层之一（2026-08-31 从 CrashContext.swift 拆分并补架构说明，行为不变）。
//
// ## 崩溃诊断体系全景（原 CrashContext.swift + CrashContextRecorder.swift）
// 1. **信号层（本文件）**：POSIX 信号处理器，仅用 async-signal-safe API 把
//    PRE-CRASH STATE（CrashSnapshotBuffer 双缓冲）与信号类型写 /tmp 文件，
//    然后 SIG_DFL + raise 交还系统生成带堆栈的 .ips（2026-08-31 修复，此前 _exit
//    绕过 CrashReporter 导致崩溃无堆栈可查）。
// 2. **事件记录层（CrashContextRecorder.swift）**：@MainActor 事件环形缓冲
//    （/tmp/vibefocus-crash-context.json）+ 启动时消费 /tmp fatal 文件与 .ips；
//    另含 .ips 解析（+IO.swift）。
// 3. **运行时快照层（CrashRuntimeSnapshot.swift）**：toggle/hook 双热路径入口调用，
//    把进程关键状态（AX 权限/前台 app/屏幕数）刷进 CrashSnapshotBuffer，
//    供信号层崩溃时落盘。
//
// ## 历史坑（注释保留原因）
// - crashSnapshotFD 启动 O_TRUNC 会清空 signal handler 写的 FATAL SIGNAL 详情
//   → 崩溃信号类型永久丢失（根因 #3），故 fatal 单独用 O_APPEND 的 crashFatalFD；
// - CrashSnapshotBuffer 曾因双缓冲长度丢失致 PRE-CRASH STATE 永远为空（7109ae5 修复）。

// MARK: - Fatal 记录文件描述符

private let crashSnapshotFD: Int32 = {
    // 路径按进程角色隔离（DiagnosticPath.swift）：TestRunner 等派生二进制写各自
    // 后缀文件，不再与主应用共享 /tmp 现场（2026-09-06 僵尸记录污染实证）。
    return open(diagnosticSnapshotLogPath(), O_WRONLY | O_CREAT | O_TRUNC, 0o644)
}()

// 致命信号记录的独立文件路径与 FD（O_APPEND 不截断）。
// 背景：crashSnapshotFD 启动时 O_TRUNC 会清空 signal handler 写入的 FATAL SIGNAL 详情，
// 导致崩溃信号类型/时刻永久丢失（屏幕热插拔崩溃 bug 因此只能靠日志推断，拿不到信号类型）。
// crashFatalFD 用 O_APPEND，下次启动不会覆盖；archivePreviousCrashFatalIfNeeded()
// 在启动期读取非空 fatal 文件 → log + 归档到 ~/Library/Logs/VibeFocus/ → 清空。
private let crashFatalPath = diagnosticFatalLogPath()
private let crashFatalFD: Int32 = {
    return open(crashFatalPath, O_WRONLY | O_CREAT | O_APPEND, 0o644)
}()

// 退出审计（ExitJournal/exits.jsonl）：handler 只做一次 write 落盘预编码行，
// installCrashSignalHandlers 时打开 FD 并按本进程 pid 预生成各信号的行。
nonisolated(unsafe) private var exitJournalFD: Int32 = -1
nonisolated(unsafe) private var fatalSignalJournalLines: [Int32: [CChar]] = [:]
// handler 内不可用 ProcessInfo（非 async-signal-safe），进程名安装期取一次。
private let signalTimeProcessName = ProcessInfo.processInfo.processName

// B375：崩溃报告文本 install 期预生成（handler 内零 String 构造零 malloc）。
// 旧版 handler 内 Swift String 拼接（sigMsg/fullText/btHeader）与 [CChar]/Array
// 字面量构造全是 malloc 面——崩溃点若在 malloc 内即死锁/二次崩溃。
nonisolated(unsafe) private var signalHeaderTexts: [Int32: [CChar]] = [:]
// "…caught at {时刻}" 之后的固定段（时刻 install 后动态，strftime 到预分配 buf）。
nonisolated(unsafe) private var signalPreCrashSection: [CChar] = []
nonisolated(unsafe) private var signalEndSection: [CChar] = []
// BACKTRACE 头三段式：前缀 + frameCount 数字（handler 内手工十进制）+ 后缀。
nonisolated(unsafe) private var signalBTHeaderPrefix: [CChar] = []
nonisolated(unsafe) private var signalBTHeaderSuffix: [CChar] = []

/// install 期构造单个信号的 header 前缀（NUL 结尾）：时刻由 handler 内 strftime 补。
private func makeSignalHeaderText(pid: Int32, signal: Int32, name: String) -> [CChar] {
    Array("FATAL SIGNAL \(signal) (\(name)) proc=\(signalTimeProcessName) pid=\(pid) caught at ".utf8CString)
}

// MARK: - 崩溃堆栈抓取（execinfo）
//
// SIGTRAP 类死亡在 CrashReporter 侧反复无 .ips（2026-09-06 多实例实证），
// backtrace_symbols_fd 是崩溃现场唯一的堆栈来源。其内部 malloc 在堆损坏时
// 可能失效——失败即退化为无堆栈，与现状持平，无回退风险。execinfo 未桥接进
// Swift 的 Darwin 模块，用 @_silgen_name 直连 libsystem 符号。
@_silgen_name("backtrace")
private func crash_backtrace(_ addrs: UnsafeMutablePointer<UnsafeMutableRawPointer?>, _ size: Int32) -> Int32

@_silgen_name("backtrace_symbols_fd")
private func crash_backtrace_symbols_fd(_ addrs: UnsafeMutablePointer<UnsafeMutableRawPointer?>, _ size: Int32, _ fd: Int32)

// MARK: - 双缓冲快照

/// async-signal-safe 的 PRE-CRASH STATE 双缓冲。
///
/// ## 场景
/// - 生产者（toggle/hook 热路径 updateCrashSnapshotFromRuntime，多线程）写 active buffer；
/// - 消费者（任意线程的 crashSignalHandler）读取落盘。
///
/// ## B375 锁纪律重设计（死锁根治）
/// 旧形态 handler 经 `readInactiveBuffer()` 取 NSLock——NSLock 在信号上下文不可用：
/// 致命信号恰打断持锁 update 的线程时 handler 永久挂死在 psynch_cvwait = 无取证、
/// 无 SIG_DFL re-raise、进程挂死（async-signal-safe 声明与机制不符，全库锁面审计产出）。
/// 修复 = **seqlock 免锁读**（CSyncPrimitives 垫片）：
/// - 生产者侧 NSLock **保留**（多写者互斥必需：toggle/overlay/hook 三线程并发 update），
///   update 末尾发布序列号（+2 恒偶）；
/// - handler 侧 `readInactiveSignalSafe` 零锁：读标量 + memcpy 对面缓冲 + seq 双读
///   校验（重试 ≤3 次，耗尽放弃快照段——退化安全，信号头与 BACKTRACE 照写）。
/// 写者写 active、读者读 inactive 物理不同缓冲；seq 兜住「翻转后改写」与「读一半」
/// 两类交错。锁内无信号上下文访问后，持锁被打断窗口不再致命（handler 不等锁）。
/// 快照缓冲单侧容量（文件级常量：类存储属性初始化器不可引用 Self 静态成员）。
private let crashSnapshotBufferSize = 16384

private final class CrashSnapshotBuffer: @unchecked Sendable {
    static let shared = CrashSnapshotBuffer()

    static let bufferSize = crashSnapshotBufferSize

    private let bufferA = UnsafeMutablePointer<CChar>.allocate(capacity: crashSnapshotBufferSize)
    private let bufferB = UnsafeMutablePointer<CChar>.allocate(capacity: crashSnapshotBufferSize)
    private var activeBuffer: UnsafeMutablePointer<CChar>
    private var lengthA: Int = 0
    private var lengthB: Int = 0
    private var activeIsA = true
    private let lock = NSLock()

    private init() {
        activeBuffer = bufferA
        bufferA.initialize(repeating: 0, count: Self.bufferSize)
        bufferB.initialize(repeating: 0, count: Self.bufferSize)
    }

    deinit {
        bufferA.deallocate()
        bufferB.deallocate()
    }

    func update(_ block: (UnsafeMutablePointer<CChar>, Int) -> Int) {
        // B375：经典 seqlock 发布——进入 +1（奇=写入中，读者立即重试）、写完 +1
        // （偶=完整轮次），release 序保证标量/缓冲写入先于版本可见。
        // 两次发布都必须在临界区内：写者间 lock 互斥使「奇→偶」严格配对——放锁外
        // 时并发写者 B 的进入 +1 会把 A 的奇数提前翻回偶（seq 恒偶但 A 还在写），
        // 读者即读到半成品撕裂态（自查抓出，轰炸回归锁覆盖）。
        lock.lock()
        vf_crash_seq_add_release(1)
        let buf = activeBuffer
        let written = block(buf, Self.bufferSize - 1)
        let len = max(0, written)
        buf.advanced(by: len).pointee = 0
        // 记录刚写入的 buffer 长度，再切换 active buffer
        if activeIsA {
            lengthA = len
        } else {
            lengthB = len
        }
        activeIsA = !activeIsA
        activeBuffer = activeIsA ? bufferA : bufferB
        activeBuffer.pointee = 0
        vf_crash_seq_add_release(1)
        lock.unlock()
    }

    func readInactiveBuffer() -> (ptr: UnsafeMutablePointer<CChar>, len: Int) {
        lock.lock()
        // inactive buffer 是当前 active 的对面
        let buf: UnsafeMutablePointer<CChar>
        let len: Int
        if activeIsA {
            buf = bufferB
            len = lengthB
        } else {
            buf = bufferA
            len = lengthA
        }
        lock.unlock()
        return (buf, len)
    }

    /// B375：信号上下文专用免锁读——把 inactive 快照拷入调用方预分配缓冲并返回长度。
    /// seqlock 校验（重试 ≤3 次）保证读到的标量与缓冲内容来自同一完整轮次；
    /// 耗尽返回 0（调用方跳过快照段，信号头/BACKTRACE 照写，退化安全）。
    /// dest 容量须 ≥ bufferSize；本方法及其调用方全程零 malloc、零锁。
    func readInactiveSignalSafe(dest: UnsafeMutablePointer<CChar>) -> Int {
        for _ in 0..<3 {
            let seqBefore = vf_crash_seq_load_acquire()
            if seqBefore & 1 == 1 { continue } // 写入中（理论不可达：发布恒 +2；防御读）
            let isA = activeIsA
            let len = isA ? lengthB : lengthA
            let src = isA ? bufferB : bufferA
            let n = max(0, min(len, Self.bufferSize - 1))
            if n > 0 {
                memcpy(dest, UnsafeRawPointer(src), n)
            }
            dest.advanced(by: n).pointee = 0
            let seqAfter = vf_crash_seq_load_acquire()
            if seqBefore == seqAfter { return n } // 稳定快照
        }
        return 0
    }
}

// MARK: - 信号处理器

/// B375：信号上下文零 malloc 的预分配缓冲（进程单例；handler 串行执行 = 单写者）。
/// install 期必须先 touch 一遍触发 static 初始化（swift_once 原子门非 signal-safe，
/// 预热后 handler 内访问为纯读）。进程生命周期持有不释放——预分配即设计。
private enum SignalScratch {
    // nonisolated(unsafe)：非 Sendable 裸指针的全局存储——安全性由「install 期
    // prewarm + handler 串行执行（单写者）」约定保证（fatalSignalJournalLines 同款）。
    nonisolated(unsafe) static let timeBuf = UnsafeMutablePointer<CChar>.allocate(capacity: 64)
    nonisolated(unsafe) static let frameCountBuf = UnsafeMutablePointer<CChar>.allocate(capacity: 16)
    nonisolated(unsafe) static let snapshotMirror = UnsafeMutablePointer<CChar>.allocate(capacity: CrashSnapshotBuffer.bufferSize)
    nonisolated(unsafe) static let stackAddrs = UnsafeMutablePointer<UnsafeMutableRawPointer?>.allocate(capacity: 64)

    static func prewarm() {
        _ = timeBuf; _ = frameCountBuf; _ = snapshotMirror; _ = stackAddrs
    }
}

private func crashSignalHandler(_ sig: Int32) {
    // B375：免锁读快照到预分配镜像（seqlock 重试 ≤3，失败 len=0 放弃快照段——
    // 信号头与 BACKTRACE 照写，退化安全；绝不取 NSLock，持锁写者被打断不再挂死）。
    let snapshotLen = CrashSnapshotBuffer.shared.readInactiveSignalSafe(
        dest: SignalScratch.snapshotMirror)

    // 时刻 → 预分配 buf（strftime/localtime_r 均 async-signal-safe）。
    var now = time(nil)
    var tmValue = tm()
    localtime_r(&now, &tmValue)
    strftime(SignalScratch.timeBuf, 64, "%Y-%m-%dT%H:%M:%S", &tmValue)

    // 2026-09-06：写入路径统一为 withCString/预生成 C 数组 + write。writev 与
    // withUnsafeMutableBytes 两条路径在真机反复只落 3-10 个二进制字节、文本整体
    // 丢失（01:24/04:30 的 8-10B 神秘归档、17:27 75472 文本缺失同成因）。
    // B375 改分段 write（header 前缀 → 时刻 → 快照段头 → 镜像 → 段尾，均预生成
    // C 数组/预分配指针，零 String 构造零 malloc——旧版 sigMsg/fullText 的 Swift
    // String 拼接是 handler 内 malloc 面）。
    func emit(_ chars: [CChar], to fd: Int32) {
        chars.withUnsafeBufferPointer { buf in
            if let base = buf.baseAddress {
                _ = write(fd, base, strlen(base))
            }
        }
    }
    func emitPtr(_ ptr: UnsafePointer<CChar>, to fd: Int32) {
        _ = write(fd, ptr, strlen(ptr))
    }
    func emitAll(to fd: Int32) {
        if let header = signalHeaderTexts[sig] { emit(header, to: fd) }
        emitPtr(SignalScratch.timeBuf, to: fd)
        emit(signalPreCrashSection, to: fd)
        if snapshotLen > 0 {
            emitPtr(SignalScratch.snapshotMirror, to: fd)
        }
        emit(signalEndSection, to: fd)
    }
    emitAll(to: crashSnapshotFD)
    // 额外写入独立 fatal FD（O_APPEND 不截断），下次启动 archivePreviousCrashFatalIfNeeded
    // 会读取归档。修复根因 #3：crashSnapshotFD 启动时 O_TRUNC 会覆盖此处写的 FATAL SIGNAL。
    // 不 close（写入数据已在内核 page cache，紧随的退出不影响落盘）。
    if crashFatalFD >= 0 {
        emitAll(to: crashFatalFD)
    }
    // 退出审计：预编码的 fatal-signal 行写入 exits.jsonl（install 期预生成，
    // handler 内一次 write，async-signal-safe）。SIGKILL 无此行——审计上
    // 「launch 无配对 exit」即外部击杀实证。
    if exitJournalFD >= 0, let line = fatalSignalJournalLines[sig] {
        line.withUnsafeBufferPointer { jbuf in
            if let base = jbuf.baseAddress {
                _ = write(exitJournalFD, base, strlen(base))
            }
        }
    }
    // 崩溃堆栈：SIGTRAP 类死亡无 .ips 时的唯一堆栈来源（见文件头 execinfo 注释）。
    // 地址数组改预分配指针（旧版 [UnsafeMutableRawPointer?](repeating:) 是 handler
    // 内 malloc）。frameCount ≤ 64 → 手工十进制转 ASCII（snprintf 的 Swift 导入
    // 不支持 variadic；String 插值是 malloc 面）。
    let frameCount = crash_backtrace(SignalScratch.stackAddrs, 64)
    if frameCount > 0 {
        if frameCount < 10 {
            SignalScratch.frameCountBuf[0] = CChar(Int8(48 + frameCount))
            SignalScratch.frameCountBuf[1] = 0
        } else {
            SignalScratch.frameCountBuf[0] = CChar(Int8(48 + frameCount / 10))
            SignalScratch.frameCountBuf[1] = CChar(Int8(48 + frameCount % 10))
            SignalScratch.frameCountBuf[2] = 0
        }
        func emitBTHeader(to fd: Int32) {
            emit(signalBTHeaderPrefix, to: fd)
            emitPtr(SignalScratch.frameCountBuf, to: fd)
            emit(signalBTHeaderSuffix, to: fd)
        }
        emitBTHeader(to: crashSnapshotFD)
        if crashFatalFD >= 0 {
            emitBTHeader(to: crashFatalFD)
        }
        crash_backtrace_symbols_fd(SignalScratch.stackAddrs, frameCount, crashSnapshotFD)
        if crashFatalFD >= 0 {
            crash_backtrace_symbols_fd(SignalScratch.stackAddrs, frameCount, crashFatalFD)
        }
    }

    close(crashSnapshotFD)
    // 2026-08-31 修复：此前直接 _exit(128+sig)，绕过 macOS CrashReporter——~/Library/Logs/
    // DiagnosticReports 里零 .ips 记录，每次崩溃只知信号类型、拿不到崩溃点堆栈，只能靠日志推断。
    // 改为重置默认处理器后重新抛出：进程按默认行为终止 → CrashReporter 生成带完整堆栈的 .ips
    // （CrashContextRecorder.bootstrap 已有 .ips 解析归因逻辑，正好衔接）。signal() 与 raise()
    // 均为 async-signal-safe。
    signal(sig, SIG_DFL)
    raise(sig)
    // 兜底：SIG_DFL 后 raise 不应返回；若返回（信号曾被阻塞）则保底退出，防止 handler 返回后
    // 回到损坏的执行现场二次 SIGSEGV 循环。
    _exit(128 + sig)
}

// MARK: - 安装与归档

func installCrashSignalHandlers() {
    // P-INST-247: 崩溃信号处理器注册耗时（6x signal syscall 注册 SIGSEGV/SIGABRT/SIGBUS/SIGFPE/SIGILL/SIGTRAP 处理器；应用启动调用，崩溃时处理器执行写崩溃快照；与 installAtExitHandler P-INST-193 同类启动注册；slow-op ≥5ms warn）。
    // 启动期先归档上次的致命信号记录（若有），再触发 crashFatalFD 的 open。
    // 顺序重要：归档可能 move 掉旧 fatal 文件，必须在 open（创建新文件）之前完成。
    // 注意：AppDelegate 在调用本函数之前必须先 CrashContextRecorder.shared
    // .capturePreviousCrashFatalDate()（fatal 文件 mtime 是崩溃循环熔断的判定输入）。
    archivePreviousCrashFatalIfNeeded()
    _ = crashFatalFD  // 触发 lazy open（O_CREAT | O_APPEND，不截断）
    // 退出审计：打开 exits.jsonl 追加 FD + 预生成各信号的审计行（handler 内零构造）。
    exitJournalFD = ExitJournal.openAppendFD()
    let journalPID = getpid()
    // B375：预生成崩溃报告文本（handler 内零构造）+ 预热 signal-safe 缓冲
    // （swift_once 初始化门非 signal-safe，handler 前必须完成）。
    signalPreCrashSection = Array("\n\n=== PRE-CRASH STATE ===\n".utf8CString)
    signalEndSection = Array("\n=== END PRE-CRASH STATE ===\n".utf8CString)
    signalBTHeaderPrefix = Array("\n=== BACKTRACE (frames=".utf8CString)
    signalBTHeaderSuffix = Array(") ===\n".utf8CString)
    SignalScratch.prewarm()
    for (sig, name) in [(SIGSEGV, "SIGSEGV"), (SIGABRT, "SIGABRT"), (SIGBUS, "SIGBUS"),
                        (SIGFPE, "SIGFPE"), (SIGILL, "SIGILL"), (SIGTRAP, "SIGTRAP")] {
        fatalSignalJournalLines[sig] = ExitJournal.cCharLineForSignal(pid: journalPID, signal: sig, name: name)
        signalHeaderTexts[sig] = makeSignalHeaderText(pid: journalPID, signal: sig, name: name)
    }
    #if PERF_INSTRUMENT
    let icshStart = Date()
    defer {
        let durMs = elapsedMilliseconds(since: icshStart)
        if durMs >= 5 { log("[CrashContext] installCrashSignalHandlers slow", level: .warn, fields: ["durationMs": String(durMs)]) }
    }
    #endif
    for sig in [SIGSEGV, SIGABRT, SIGBUS, SIGFPE, SIGILL] {
        signal(sig, crashSignalHandler)
    }
    signal(SIGTRAP, crashSignalHandler)
}

func installAtExitHandler() {
    // P-INST-193: atexit handler 注册耗时（atexit syscall 注册退出回调；应用启动调用，注册的回调在进程退出时执行 open/write/close 文件 I/O 写崩溃快照日志）。
    #if PERF_INSTRUMENT
    let iaeStart = Date()
    defer {
        let durMs = elapsedMilliseconds(since: iaeStart)
        if durMs >= 5 { log("[CrashContext] installAtExitHandler slow", level: .warn, fields: ["durationMs": String(durMs)]) }
    }
    #endif
    atexit {
        let msg = "VibeFocus exiting via atexit (likely normal termination)\n"
        msg.withCString { ptr in
            let fd = open(diagnosticSnapshotLogPath(), O_WRONLY | O_CREAT | O_APPEND, 0o644)
            if fd != -1 {
                write(fd, ptr, strlen(ptr))
                close(fd)
            }
        }
        // 退出审计兜底：显式 recordExit 的路径（lock 失败/复用已有实例）已写过专属
        // reason，此处只补「正常 Quit / 正常 exit」的 clean 记录。
        ExitJournal.recordCleanExitIfUnrecorded()
    }
}

/// 启动期：归档上次的致命信号记录（若存在）。
///
/// 读取 crashFatalPath，若非空说明上次崩溃（signal handler 向该文件写了 FATAL SIGNAL），
/// 写入应用正常日志后 move 到 ~/Library/Logs/VibeFocus/crash-fatal-<timestamp>.log 保留，
/// 再清空原文件。修复根因 #3：此前 signal handler 写的 FATAL SIGNAL 被 crashSnapshotFD
/// 的启动 O_TRUNC 覆盖，导致崩溃信号类型永久丢失。
///
/// 此函数仅在启动期（installCrashSignalHandlers）调用，非 signal handler 路径，
/// 可自由使用 FileManager / Date / log 等非 async-signal-safe API。
/// B343 测试缝：路径参数化（默认值即生产路径，调用方零改动），使归档成功
/// 分支可在临时目录直测，不碰真实 ~/Library/Logs。
func archivePreviousCrashFatalIfNeeded(
    fatalPath: String = crashFatalPath,
    archiveDirectory: String = NSHomeDirectory() + "/Library/Logs/VibeFocus"
) {
    let fm = FileManager.default
    guard fm.fileExists(atPath: fatalPath) else { return }
    guard let attrs = try? fm.attributesOfItem(atPath: fatalPath),
          let size = attrs[.size] as? Int, size > 0 else {
        // 空文件：直接删除，确保干净起点。
        try? fm.removeItem(atPath: fatalPath)
        return
    }

    let content = (try? String(contentsOfFile: fatalPath, encoding: .utf8)) ?? "(unreadable)"
    // 写入应用正常日志，让常规日志检索能找到上次崩溃的信号类型（无需翻 /tmp）
    log("Previous crash fatal record detected, archiving", level: .error, fields: [
        "crashFatal": content
    ])

    // 归档到应用日志目录（带时间戳，避免被下次覆盖）
    let logDir = archiveDirectory
    try? fm.createDirectory(atPath: logDir, withIntermediateDirectories: true)
    let df = DateFormatter()
    df.dateFormat = "yyyyMMdd-HHmmss"
    df.locale = Locale(identifier: "en_US_POSIX")
    let archivePath = "\(logDir)/crash-fatal-\(df.string(from: Date())).log"
    if fm.fileExists(atPath: archivePath) {
        try? fm.removeItem(atPath: archivePath)
    }
    do {
        try fm.moveItem(atPath: fatalPath, toPath: archivePath)
    } catch {
        // move 失败则直接清空原文件，避免下次启动重复归档同一记录
        try? fm.removeItem(atPath: fatalPath)
    }
}

// MARK: - 快照缓冲入口

func updateCrashSnapshot(_ block: (UnsafeMutablePointer<CChar>, Int) -> Int) {
    CrashSnapshotBuffer.shared.update(block)
}

/// B250 测试读缝（默认零调用、零行为变化）：读 inactive 快照缓冲的内容与长度。
/// 生产读通道只在 crashSignalHandler（raise 即退出）内，进程内不可达；
/// 本缝让双缓冲翻转语义可被单测锁定。
func crashSnapshotReadInactive() -> (text: String, len: Int) {
    let (ptr, len) = CrashSnapshotBuffer.shared.readInactiveBuffer()
    let text = len > 0 ? String(cString: UnsafeRawPointer(ptr).assumingMemoryBound(to: CChar.self)) : ""
    return (text, len)
}

/// B375 测试缝（默认零调用、零行为变化）：免锁读 inactive 快照到调用方缓冲并返回
/// 字节数。与 crashSnapshotReadInactive 同源（readInactiveSignalSafe vs
/// readInactiveBuffer）——seqlock 三态（稳定读/写入中重试/耗尽放弃）与撕裂防护
/// 可被单测并发轰炸穷举，零锁路径与生产 handler 完全同款。
func crashSnapshotReadInactiveSignalSafe(dest: UnsafeMutablePointer<CChar>, capacity: Int) -> Int {
    precondition(capacity >= CrashSnapshotBuffer.bufferSize, "mirror 缓冲须 ≥ bufferSize")
    return CrashSnapshotBuffer.shared.readInactiveSignalSafe(dest: dest)
}
