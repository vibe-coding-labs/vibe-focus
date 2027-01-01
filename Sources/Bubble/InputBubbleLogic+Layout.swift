import AppKit
import Foundation

// MARK: - 输入气泡布局几何与面板计划（从 InputBubbleLogic.swift 机械拆出，第四十八轮 T3，零行为变更）
// InputBubbleLayout 锚点/位置记忆/拖拽尺寸/内容布局 + 跟随定位；与决策计划分离。

/// 气泡锚点布局（AppKit 全局坐标，bottom-left 原点）：贴目标窗左下角内侧，
/// 水平/垂直双轴夹进屏幕 visibleFrame；退化（气泡比屏宽/高）时贴 visible 左/下缘。
enum InputBubbleLayout {

    /// CG 全局坐标（top-left 原点）y → AppKit 全局坐标 y。
    /// 主屏高度 = NSScreen.screens 首元素（含菜单栏主屏）frame.height，由调用方传入。
    /// 换算单源在 CoordinateKit.cocoaPoint（本函数只保留气泡域命名）。
    static func appKitY(fromCGY cgY: CGFloat, primaryScreenHeight: CGFloat) -> CGFloat {
        CoordinateKit.cocoaPoint(
            fromQuartz: CGPoint(x: 0, y: cgY),
            primaryHeight: primaryScreenHeight
        ).y
    }

    /// CG 全局 frame → AppKit 全局 frame（仅 y 翻转；x 同轴）。
    static func appKitFrame(fromCGFrame cgFrame: CGRect, primaryScreenHeight: CGFloat) -> CGRect {
        CoordinateKit.cocoaRect(fromQuartz: cgFrame, primaryHeight: primaryScreenHeight)
    }

    /// 锚点 = 目标窗 minX/minY + margin（气泡坐在窗内左下），再双轴夹进 visibleFrame。
    static func anchorOrigin(
        targetAppKitFrame: CGRect,
        bubbleSize: CGSize,
        visibleFrame: CGRect,
        margin: CGFloat
    ) -> CGPoint {
        let rawX = targetAppKitFrame.minX + margin
        let rawY = targetAppKitFrame.minY + margin
        let xLower = visibleFrame.minX + margin
        let yLower = visibleFrame.minY + margin
        // 退化保护：气泡比屏还宽/高时 upper 取下限，气泡仍完整落在屏内左/下缘
        let xUpper = max(visibleFrame.maxX - bubbleSize.width - margin, xLower)
        let yUpper = max(visibleFrame.maxY - bubbleSize.height - margin, yLower)
        return CGPoint(x: min(max(rawX, xLower), xUpper),
                       y: min(max(rawY, yLower), yUpper))
    }

    // MARK: 位置记忆（B162）

    /// 用户拖动记忆 frame 的持久化编码（AppKit 全局坐标 "x,y,w,h"）。
    static func encodeFrame(_ frame: CGRect) -> String {
        "\(frame.origin.x),\(frame.origin.y),\(frame.width),\(frame.height)"
    }

    /// 位置记忆解码；格式不符回落 nil（按无记忆处理走锚点）。
    static func decodeFrame(_ raw: String) -> CGRect? {
        let parts = raw.split(separator: ",").compactMap { Double($0) }
        guard parts.count == 4 else { return nil }
        return CGRect(x: parts[0], y: parts[1], width: parts[2], height: parts[3])
    }

    /// 用户记忆位置 → 目标屏 visibleFrame 内夹取（尺寸用当前气泡尺寸；
    /// 记忆位置在另一块屏/屏外时拉回屏内，退化同 anchorOrigin 取下限）。
    static func clampedOrigin(position: CGPoint, bubbleSize: CGSize, visibleFrame: CGRect) -> CGPoint {
        let xUpper = max(visibleFrame.maxX - bubbleSize.width, visibleFrame.minX)
        let yUpper = max(visibleFrame.maxY - bubbleSize.height, visibleFrame.minY)
        return CGPoint(x: min(max(position.x, visibleFrame.minX), xUpper),
                       y: min(max(position.y, visibleFrame.minY), yUpper))
    }

    // MARK: 右下角拖拽调尺寸（B175）

    /// 拖拽中的实时尺寸：连续 clamp 到合法域（不按步进量化——拖拽要顺滑，
    /// 松手时才经 clampedWidth/clampedHeight 量化并持久化）。
    static func resizedSize(startSize: CGSize, widthDelta: CGFloat, heightDelta: CGFloat) -> CGSize {
        let widthRange = InputBubblePreferences.widthRange
        let heightRange = InputBubblePreferences.heightRange
        return CGSize(
            width: min(max(startSize.width + widthDelta, widthRange.min), widthRange.max),
            height: min(max(startSize.height + heightDelta, heightRange.min), heightRange.max)
        )
    }

    /// 右下角拖拽 = 左上角固定（AppKit y 向上）：origin 随高度变化反向平移。
    static func resizedOrigin(startOrigin: CGPoint, startSize: CGSize, newSize: CGSize) -> CGPoint {
        CGPoint(x: startOrigin.x, y: startOrigin.y + (startSize.height - newSize.height))
    }

    // MARK: 语音气泡让位（B186：LazyTyper 录音气泡出现在我们气泡之上）

    /// 识别 LazyTyper 录音气泡窗口（事实源）：owner 含 LazyTyper 且尺寸落在
    /// 录音气泡域（320×170 逻辑 ± 容差）。状态项(34×24)/主窗(~1300×818)/他 app 均不匹配。
    static func isVoiceBubbleWindow(ownerName: String?, width: CGFloat, height: CGFloat) -> Bool {
        guard ownerName?.contains("LazyTyper") == true else { return false }
        return width >= 280 && width <= 400 && height >= 140 && height <= 220
    }

    // MARK: 气泡内容布局（B175：提示文案 + 滚动输入区 + 提交钮 + 缩放把手；B183：+关闭钮；
    //       B196：+历史入口钮贴底栏最左）

    /// 按面板尺寸摆内容（唯一事实源：builtPanel 初建 / 拖拽 relayout / 设置页联动
    /// relayout 三方共用）。底栏左→右：历史钮、提示文案；右端依次提交钮、缩放把手；
    /// B183 关闭钮（✕）贴右上角，压在滚动区上沿（子视图序在 scroll 之后=可点）。
    /// B385：样式参与布局（关键——同一个尺寸在 compact/wide 样式下各控件位置不同）。
    /// 无参入口 = standard 样式（与 B175 起沿用的数值逐像素一致）。
    static func contentFrames(for size: CGSize) -> (hint: CGRect, scroll: CGRect, button: CGRect, grip: CGRect, close: CGRect, history: CGRect) {
        contentFrames(for: size, style: InputBubbleStyleSpec.standard)
    }

    static func contentFrames(
        for size: CGSize,
        style: InputBubbleStyleSpec
    ) -> (hint: CGRect, scroll: CGRect, button: CGRect, grip: CGRect, close: CGRect, history: CGRect) {
        let gripSide = style.gripSide
        let buttonSize = CGSize(width: style.buttonWidth, height: style.buttonHeight)
        // 底栏垂直居中：控件在 [barBottom, barHeight] 区间内居中（standard 下与旧值一致）
        let barBottom = style.barHeight
        let grip = CGRect(x: size.width - gripSide - style.gripTrailing,
                          y: (barBottom - gripSide) / 2 + style.gripYOffset,
                          width: gripSide, height: gripSide)
        let button = CGRect(
            x: grip.minX - style.buttonGripGap - buttonSize.width,
            y: style.buttonY,
            width: buttonSize.width,
            height: buttonSize.height
        )
        // B196：历史入口钮贴最左（「历史」二字 10pt），提示文案让位其右
        let historyX = style.barInsetX
        let history = CGRect(x: historyX, y: style.historyY,
                             width: style.showHistoryButton ? style.historyWidth : 0,
                             height: style.historyHeight)
        // 提示文案右缘距提交钮由 style.hintRightGap 控制（standard 6；
        // 旧公式 `button.minX - history.maxX - 11` 且 hintX = history.maxX + 5，
        // 净差即 6；standard 下逐像素等价，coordGeom 域有断言锁）。
        let hintX = style.showHistoryButton ? history.maxX + style.controlGap : historyX
        let hint = CGRect(x: hintX, y: style.hintY,
                          width: max(button.minX - hintX - style.hintRightGap, 0),
                          height: style.hintHeight)
        let scroll = CGRect(
            x: style.contentInsetX, y: barBottom,
            width: max(size.width - style.contentInsetX * 2, 0),
            height: max(size.height - barBottom - style.contentTopGap,
                        // 最小一行高度：尺寸贴近底栏时不产负高度
                        style.scrollMinHeight)
        )
        let closeSide = style.closeSide
        let close = CGRect(x: size.width - closeSide - style.closeMargin,
                           y: size.height - closeSide - style.closeMargin,
                           width: closeSide, height: closeSide)
        return (hint, scroll, button, grip, close, history)
    }

    // MARK: 跟随定位（B183：绑定跟随模式）

    /// 目标窗位移 → 气泡新 origin（保持用户看到的相对偏移，拖动过也保拖动偏移）。
    /// AppKit 全局坐标；越界夹取由调用方走 clampedOrigin + 所在屏可视区。
    static func followOrigin(
        bubbleOrigin: CGPoint,
        windowOriginBefore: CGPoint,
        windowOriginNow: CGPoint
    ) -> CGPoint {
        CGPoint(
            x: bubbleOrigin.x + (windowOriginNow.x - windowOriginBefore.x),
            y: bubbleOrigin.y + (windowOriginNow.y - windowOriginBefore.y)
        )
    }
}

