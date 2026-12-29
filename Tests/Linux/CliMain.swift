import Foundation

// Tests/Linux/CliMain.swift — Linux CLI 端到端实测的可执行入口（第四十八轮 T4）。
// 与 Sources/AppEntry/AppEntry.swift 的 CLI 分发段逐行同构：
//   AgentCLIRouter.parse(argv) → invalid 退 2 / command 走 AgentCLI.run。
// 区别：不启动 SwiftUI App，仅打印结果并退出（Linux 无 AppKit/SwiftUI）。
// 注意：多文件编译时入口必须写成顶层函数（@main struct 或 main.swift 命名）；
// 这里由 LinuxCliHarnessMain.main() 作顶层入口。
// 由 scripts/linux_cli_harness.sh 以 `-parse-as-library` 编译。

@main
struct LinuxCliHarnessMain {
    static func main() {
        let args = Array(CommandLine.arguments.dropFirst())
        switch AgentCLIRouter.parse(args) {
        case .notOurs:
            print("notOurs")
            exit(0)
        case .invalid(let message):
            FileHandle.standardError.write(Data("参数错误: \(message)\n\n\(AgentCLIRouter.usage)\n".utf8))
            fflush(stdout)
            exit(2)
        case .command(let command):
            fflush(stdout)
            // 测试隔离缝：Linux harness 同机多会话共用真实 $HOME，VIBEFOCUS_CLI_HOME 可把
            // skill/mcp/主题/样式文件操作定向到临时目录（生产 AppEntry 用默认 NSHomeDirectory）。
            let env = ProcessInfo.processInfo.environment
            let home = env["VIBEFOCUS_CLI_HOME"] ?? NSHomeDirectory()
            let code = AgentCLI.run(command, home: home, preferCFPreferences: env["VIBEFOCUS_CLI_CFPREFS"] == "1")
            fflush(stdout)
            exit(code)
        }
    }
}
