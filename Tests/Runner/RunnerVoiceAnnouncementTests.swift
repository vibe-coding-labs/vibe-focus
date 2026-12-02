import Foundation
@testable import VibeFocusKit

// Tests/Runner/RunnerVoiceAnnouncementTests.swift — B216：语音播报 LLM prompt 构造纯函数
// 直测（B197 提缝的 llmSystemPrompt / llmUserContent 此前 0 覆盖——pendingQuestion 分支
// 与 2000 字截断是播报文案的最终形态，锁死防漂移）。

extension RunnerHarness {
    func runVoiceAnnouncementTests() {
        // ===== llmSystemPrompt：总结指令 + 待问前缀分支 =====
        let base = VoiceAnnouncementManager.llmSystemPrompt(pendingQuestion: false, maxChars: 30)
        check("voice: system prompt 含字数上限", base.contains("不超过30字") && base.contains("一句话总结"))
        check("voice: 非待问不带前缀要求", !base.contains("需要你的输入"))
        let waiting = VoiceAnnouncementManager.llmSystemPrompt(pendingQuestion: true, maxChars: 30)
        check("voice: 待问分支要求点出等你回复", waiting.contains("需要你的输入，"))
        check("voice: 待问 prompt 含基础指令", waiting.contains("不超过30字"))

        // ===== llmUserContent：上下文在前消息压轴 + 2000 字截断 =====
        let plain = VoiceAnnouncementManager.llmUserContent(message: "最后一条", context: [])
        check("voice: 无上下文 → 纯消息", plain == "最后一条")
        let joined = VoiceAnnouncementManager.llmUserContent(message: "压轴", context: ["旧一", "旧二"])
        check("voice: 上下文 --- 分隔且消息压轴", joined == "旧一\n---\n旧二\n---\n压轴")

        let long = String(repeating: "字", count: 2500)
        let truncated = VoiceAnnouncementManager.llmUserContent(message: long, context: [])
        check("voice: 超 2000 字截断保留尾部", truncated.count == 2000
              && truncated.hasSuffix(String(repeating: "字", count: 2000)))
        // 截断后尾部仍是最后一条消息（压轴语义在截断下也成立）
        let tailCheck = VoiceAnnouncementManager.llmUserContent(message: "TAIL-MARK", context: [String(repeating: "c", count: 2100)])
        check("voice: 截断保留末尾消息标记", tailCheck.count == 2000 && tailCheck.hasSuffix("TAIL-MARK"))

        // ===== B346：preview(config:) 四路分发（注入配置，不写生产偏好） =====
        let voice = VoiceAnnouncementManager.shared
        let savedProvider = voice.synthesizerProvider
        defer {
            voice.stopAll()
            voice.synthesizerProvider = savedProvider
        }
        let mock = MockSynthesizerProvider()
        voice.synthesizerProvider = mock

        // mode=none：入口早退，不发声
        voice.preview(config: .default)
        check("voicePreview: mode none 早退不发声", !mock.synthesizer.startCalled)

        // 生产包装器 preview()：CI 偏好为默认 none，安全覆盖转发层；
        // 若实机偏好非 none 则跳过（避免测试真实发声）。
        if voice.preferences.mode == .none {
            voice.preview()
            check("voicePreview: 生产包装器在 none 下转发且不发声",
                  !mock.synthesizer.startCalled)
        } else {
            check("voicePreview: 生产包装器跳过（偏好非 none，避免真实发声）", true)
        }

        // template：变量插值后送合成器
        var config = VoiceAnnouncementPreferences.default
        config.mode = .template
        config.templateText = "{project_name} 完成"
        voice.preview(config: config)
        check("voicePreview: template 插值后送合成器",
              mock.synthesizer.startCalled
              && (mock.synthesizer.startedText?.hasSuffix("完成") ?? false))
        voice.stopAll()
        mock.synthesizer.resetRecording()

        // audioFile 未选文件：提示朗读
        config.mode = .audioFile
        config.audioFilePath = nil
        voice.preview(config: config)
        check("voicePreview: audioFile 未选文件走提示朗读",
              mock.synthesizer.startedText == "未选择音频文件")
        voice.stopAll()
        mock.synthesizer.resetRecording()

        // audioFile 路径不存在：playAudioFile 回退「对话完成」
        config.audioFilePath = "/nonexistent/vf-b346-preview.wav"
        voice.preview(config: config)
        check("voicePreview: audioFile 文件缺失回退朗读",
              mock.synthesizer.startedText == "对话完成")
        voice.stopAll()
        mock.synthesizer.resetRecording()

        // ===== B347：announceCompletion(config:) 分发（注入配置，不写生产偏好） =====
        let payload = ClaudeHookPayload(
            event: .stop, sessionID: "b347", source: "test", timestamp: nil,
            cwd: "/tmp/vf-b347", model: "b347-model",
            terminalCtx: TerminalContext(
                termSessionID: nil, itermSessionID: nil, kittyWindowID: nil,
                weztermPane: nil, tty: nil, ppid: nil,
                claudeProjectDir: "/tmp/vf-b347", windowID: nil, machineLabel: nil),
            lastAssistantMessage: "done", transcriptPath: nil)

        var announceConfig = VoiceAnnouncementPreferences.default
        voice.announceCompletion(payload: payload, config: announceConfig)
        check("voiceAnnounce: mode none 早退不入队不发声",
              !mock.synthesizer.startCalled && voice.pendingAnnouncements.isEmpty)

        announceConfig.mode = .template
        announceConfig.templateText = "{project_name} 完成"
        voice.announceCompletion(payload: payload, config: announceConfig)
        check("voiceAnnounce: template 插值入队并送合成器",
              mock.synthesizer.startCalled
              && (mock.synthesizer.startedText?.hasSuffix("完成") ?? false))
        voice.stopAll()
        mock.synthesizer.resetRecording()

        announceConfig.mode = .audioFile
        announceConfig.audioFilePath = nil
        voice.announceCompletion(payload: payload, config: announceConfig)
        check("voiceAnnounce: audioFile 未选文件回退「对话完成」",
              mock.synthesizer.startedText == "对话完成")
        voice.stopAll()

        // ===== B366：audioFile 非空路径入队 + 待问收尾追加等待提示 =====
        // transcript 尾部是问句 → pendingQuestion=true：音频入队后补一条等待提示
        // （音频无法插话，只能追加）；缺文件回落「对话完成」朗读。
        let qDir = NSTemporaryDirectory() + "vf-b366-q-\(UUID().uuidString.prefix(8))"
        try? FileManager.default.createDirectory(atPath: qDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(atPath: qDir) }
        let qPath = qDir + "/session.jsonl"
        let qLine = #"{"type":"assistant","message":{"role":"assistant","content":[{"type":"text","text":"要继续吗？"}]}}"#
        FileManager.default.createFile(atPath: qPath, contents: Data(qLine.utf8))
        let qPayload = ClaudeHookPayload(
            event: .stop, sessionID: "b366-q", source: "test", timestamp: nil,
            cwd: "/tmp/vf-b366", model: nil, terminalCtx: nil,
            lastAssistantMessage: nil, transcriptPath: qPath)
        var qConfig = VoiceAnnouncementPreferences.default
        qConfig.mode = .audioFile
        qConfig.audioFilePath = "/nonexistent/vf-b366-audio.wav"
        mock.synthesizer.resetRecording()
        voice.announceCompletion(payload: qPayload, config: qConfig)
        check("voiceAnnounce: audioFile 非空路径入队且缺文件回落朗读",
              mock.synthesizer.startedText == "对话完成")
        check("voiceAnnounce: 待问收尾在音频后追加等待提示入队",
              voice.pendingAnnouncements.count == 1)
        voice.stopAll()

        // ===== B366：speakFallback 末端兜底（空消息 + 空模板 → 念「对话完成」） =====
        // 该行此前零覆盖：LLM 失败、lastAssistantMessage 为空、模板也被用户清空时，
        // 兜底链最后一跳保证任何路径都有声音反馈。
        let savedTemplate = voice.preferences.templateText
        defer { voice.updateTemplateText(savedTemplate) }
        voice.updateTemplateText("")
        mock.synthesizer.resetRecording()
        voice.speakFallback(message: "", maxChars: 100)
        check("voiceFallback: 空消息 + 空模板 → 兜底念「对话完成」",
              mock.synthesizer.startedText == "对话完成")
        voice.stopAll()
    }
}
