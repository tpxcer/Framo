import AppKit
import LocalShotCore
import LocalShotVision

@MainActor
final class OCRResultModel: ObservableObject {
    @Published private(set) var blocks: [OCRTextBlock] = []
    @Published private(set) var isLoading = true
    @Published var errorMessage: String?
    @Published private(set) var copiedAll = false
    @Published private(set) var copiedBlockID: UUID?

    let asset: CaptureAsset
    private var recognitionTask: Task<Void, Never>?
    private var copiedFeedbackTask: Task<Void, Never>?

    init(asset: CaptureAsset) {
        self.asset = asset
        recognize()
    }

    var combinedText: String {
        blocks.map(\.text).joined(separator: "\n")
    }

    func recognize() {
        recognitionTask?.cancel()
        isLoading = true
        errorMessage = nil

        let imageURL = asset.url
        recognitionTask = Task { [weak self] in
            do {
                let recognizedBlocks = try await VisionOCRService().recognizeText(in: imageURL)
                try Task.checkCancellation()
                guard let self else {
                    return
                }
                blocks = recognizedBlocks
                isLoading = false
                recognitionTask = nil
            } catch is CancellationError {
                guard let self else {
                    return
                }
                isLoading = false
                recognitionTask = nil
            } catch {
                guard let self else {
                    return
                }
                blocks = []
                isLoading = false
                errorMessage = error.localizedDescription
                recognitionTask = nil
            }
        }
    }

    deinit {
        recognitionTask?.cancel()
        copiedFeedbackTask?.cancel()
    }

    func copyAll() {
        if copy(combinedText) {
            triggerCopiedFeedback(all: true, blockID: nil)
        } else {
            clearCopiedFeedback()
        }
    }

    func copyBlock(_ block: OCRTextBlock) {
        if copy(block.text) {
            triggerCopiedFeedback(all: false, blockID: block.id)
        } else {
            clearCopiedFeedback()
        }
    }

    @discardableResult
    func copy(_ text: String) -> Bool {
        guard !text.isEmpty else {
            return false
        }
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        return pasteboard.setString(text, forType: .string)
    }

    private func clearCopiedFeedback() {
        copiedFeedbackTask?.cancel()
        copiedFeedbackTask = nil
        copiedAll = false
        copiedBlockID = nil
    }

    private func triggerCopiedFeedback(all: Bool, blockID: UUID?) {
        copiedFeedbackTask?.cancel()
        copiedAll = all
        copiedBlockID = blockID
        copiedFeedbackTask = Task { @MainActor [weak self] in
            do {
                try await Task.sleep(nanoseconds: 1_000_000_000)
            } catch {
                return
            }
            guard !Task.isCancelled else { return }
            self?.copiedAll = false
            self?.copiedBlockID = nil
        }
    }
}
