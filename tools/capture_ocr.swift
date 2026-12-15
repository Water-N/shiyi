// macOS-only capture validation. Uses Apple's on-device Vision; no network requests.
import Foundation
import Vision

guard CommandLine.arguments.count == 2 else { exit(2) }
do {
    let request = VNRecognizeTextRequest()
    request.recognitionLevel = .accurate
    request.recognitionLanguages = ["zh-Hans", "en-US"]
    request.usesLanguageCorrection = true
    request.customWords = ["食宜", "千卡", "蛋白质", "勋章", "菜谱"]
    let handler = VNImageRequestHandler(url: URL(fileURLWithPath: CommandLine.arguments[1]), options: [:])
    try handler.perform([request])
    let text = (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: "\n")
    let data = try JSONEncoder().encode(text)
    print(String(decoding: data, as: UTF8.self))
} catch {
    fputs("Capture text recognition failed: \(error.localizedDescription)\n", stderr)
    exit(1)
}
