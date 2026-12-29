import Foundation

// Tests/Linux/McpBridgeHarnessMain.swift — Linux 下真实 VibeFocusMCP stdio 桥的镜像入口（第四十八轮 T4）。
//
// 与 Sources/MCPBridge/main.swift 逻辑同构：
//   readLine → MCPProtocol.handleMessage(performAPI: 真实 curl 子进程) → 打印响应。
// 区别：MCPBridge/main.swift 写 `import VibeFocusKit` 且顶层代码，无法直接多文件编入
// Linux harness；本文件把同构的 stdio 循环 + runCurl/performAPI 壳用同一真实
// MCPProtocol 源文件（Sources/Api/MCPProtocol.swift）编译，跑真实 JSON-RPC 链路。
// 由 scripts/linux_cli_harness.sh 以 `--mcp` 模式编译为 .build-linux-pure/linux_mcp_harness。

private func runCurl(_ args: [String], timeout: TimeInterval) -> (exitCode: Int32, stdout: String)? {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/usr/bin/curl")
    process.arguments = args
    let stdoutPipe = Pipe()
    let stderrPipe = Pipe()
    process.standardOutput = stdoutPipe
    process.standardError = stderrPipe
    do {
        try process.run()
    } catch {
        return nil
    }
    let deadline = Date().addingTimeInterval(timeout)
    let timer = Timer.scheduledTimer(withTimeInterval: 0.2, repeats: true) { _ in
        if Date() > deadline, process.isRunning {
            process.terminate()
        }
    }
    defer { timer.invalidate() }
    let stdoutData = stdoutPipe.fileHandleForReading.readDataToEndOfFile()
    _ = stderrPipe.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    return (process.terminationStatus, String(data: stdoutData, encoding: .utf8) ?? "")
}

func performAPI(method: String, path: String, body: Data?) -> (httpStatus: Int, body: Data) {
    let env = ProcessInfo.processInfo.environment
    let home = env["VIBEFOCUS_CLI_HOME"] ?? NSHomeDirectory()
    let connection = AgentCLIConnection.load(home: home, preferCFPreferences: env["VIBEFOCUS_CLI_CFPREFS"] == "1")
    var args = [
        "-s", "--max-time", "40",
        "-X", method,
        "-H", "X-VibeFocus-Token: \(connection.token ?? "")",
        "-w", "\n%{http_code}"
    ]
    if let body {
        let text = String(data: body, encoding: .utf8) ?? "{}"
        args += ["-H", "Content-Type: application/json", "-d", text]
    }
    args.append("http://127.0.0.1:\(connection.port)\(path)")

    guard let result = runCurl(args, timeout: 45), result.exitCode == 0 else {
        let unreachable = "{\"ok\":false,\"code\":\"app_unreachable\",\"message\":\"VibeFocus app 不可达（未在运行或未启用 Agent 接入）\"}"
        return (0, Data(unreachable.utf8))
    }
    let output = result.stdout
    var jsonPart = output
    var statusPart = ""
    if let lastNewline = output.lastIndex(of: "\n") {
        statusPart = String(output[output.index(after: lastNewline)...]).trimmingCharacters(in: .whitespacesAndNewlines)
        jsonPart = String(output[..<lastNewline])
    }
    let status = Int(statusPart) ?? 500
    return (status, Data(jsonPart.utf8))
}

@main
struct LinuxMcpHarnessMain {
    static func main() {
        while let line = readLine(strippingNewline: true) {
            guard !line.isEmpty else { continue }
            if let response = MCPProtocol.handleMessage(Data(line.utf8), performAPI: performAPI) {
                print(String(data: response, encoding: .utf8) ?? "{}")
                fflush(stdout)
            }
        }
    }
}
