import Foundation

public enum CaptureSessionKind: Equatable, Sendable {
    case area
    case window
    case fullScreen
    case scrolling
    case recognizeText
    case recording
}

public enum CaptureSelectionKind: Equatable, Sendable {
    case area
    case window
    case recognizeText
    case recording
}

public enum CaptureSessionPhase: Equatable, Sendable {
    case idle
    case preparing(CaptureSessionKind)
    case selecting(CaptureSelectionKind)
    case finalizing(CaptureSessionKind)
    case scrolling
    case recording
}

public struct CaptureSessionStateMachine: Equatable, Sendable {
    public private(set) var phase: CaptureSessionPhase = .idle
    public private(set) var generation: UInt64 = 0

    public init() {}

    public var isBusy: Bool {
        phase != .idle
    }

    public var isRecording: Bool {
        phase == .recording
    }

    public var isScrolling: Bool {
        phase == .scrolling
    }

    public var isSelecting: Bool {
        if case .selecting = phase {
            return true
        }
        return false
    }

    public var isPreparing: Bool {
        if case .preparing = phase {
            return true
        }
        return false
    }

    public var canCancelSafelyFromMenu: Bool {
        switch phase {
        case .preparing, .selecting, .scrolling:
            true
        case .idle, .finalizing, .recording:
            false
        }
    }

    public var statusDisplayText: String {
        switch phase {
        case .idle:
            ""
        case .preparing(.recording):
            "正在准备屏幕录制…"
        case .preparing:
            "正在准备截图…"
        case .selecting(.recording):
            "正在选择录制区域…"
        case .selecting:
            "正在框选截图区域…"
        case .finalizing(.recording):
            "正在完成屏幕录制…"
        case .finalizing:
            "正在保存截图…"
        case .scrolling:
            "正在进行区域长截图…"
        case .recording:
            "正在录制屏幕…"
        }
    }

    @discardableResult
    public mutating func beginPreparing(_ kind: CaptureSessionKind) -> UInt64? {
        guard phase == .idle else {
            return nil
        }
        generation &+= 1
        phase = .preparing(kind)
        return generation
    }

    @discardableResult
    public mutating func beginSelecting(_ kind: CaptureSelectionKind) -> UInt64? {
        guard phase == .idle else {
            return nil
        }
        generation &+= 1
        phase = .selecting(kind)
        return generation
    }

    @discardableResult
    public mutating func transitionToSelecting(
        _ kind: CaptureSelectionKind,
        generation expected: UInt64
    ) -> Bool {
        guard generation == expected, phase != .idle else {
            return false
        }
        phase = .selecting(kind)
        return true
    }

    @discardableResult
    public mutating func transitionToFinalizing(
        _ kind: CaptureSessionKind,
        generation expected: UInt64
    ) -> Bool {
        guard generation == expected, phase != .idle else {
            return false
        }
        phase = .finalizing(kind)
        return true
    }

    @discardableResult
    public mutating func transitionToScrolling(generation expected: UInt64) -> Bool {
        guard generation == expected, phase != .idle else {
            return false
        }
        phase = .scrolling
        return true
    }

    @discardableResult
    public mutating func transitionToRecording(generation expected: UInt64) -> Bool {
        guard generation == expected, phase != .idle else {
            return false
        }
        phase = .recording
        return true
    }

    @discardableResult
    public mutating func finish(generation expected: UInt64) -> Bool {
        guard generation == expected else {
            return false
        }
        phase = .idle
        return true
    }

    @discardableResult
    public mutating func cancelNonRecording() -> Bool {
        guard canCancelSafelyFromMenu else {
            return false
        }
        generation &+= 1
        phase = .idle
        return true
    }
}
