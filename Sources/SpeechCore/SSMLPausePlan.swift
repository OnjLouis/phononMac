import Foundation

public enum SpeechPart: Equatable {
    case speech(String, sourceOffset: Int = 0)
    case silence(Int)
}

struct SSMLPausePlan {
    private static let maxBreak = 2_000.0
    private static let requestBudget = 10_000
    private var marks: [(offset: Int, millis: Int)] = []
    private var scheduled = 0
    var isEmpty: Bool { marks.isEmpty }

    mutating func add(after text: String, attributes: [String: String]) {
        let remaining = Self.requestBudget - scheduled
        guard remaining > 0 else { return }
        let millis = min(remaining, Self.duration(attributes))
        guard millis > 0 else { return }
        marks.append((text.utf16.count, millis))
        scheduled += millis
    }

    func parts(in text: String) -> [SpeechPart] {
        let source = text as NSString
        var parts: [SpeechPart] = []
        var offset = 0
        func appendSpeech(to end: Int) {
            let raw = source.substring(with: NSRange(location: offset, length: end - offset))
            let first = (raw as NSString).rangeOfCharacter(from: CharacterSet.whitespacesAndNewlines.inverted)
            let piece = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if !piece.isEmpty { parts.append(.speech(piece, sourceOffset: offset + first.location)) }
        }
        for mark in marks {
            appendSpeech(to: mark.offset)
            if case .silence(let previous)? = parts.last {
                parts[parts.count - 1] = .silence(previous + mark.millis)
            } else {
                parts.append(.silence(mark.millis))
            }
            offset = mark.offset
        }
        appendSpeech(to: source.length)
        return parts
    }

    private static func duration(_ attributes: [String: String]) -> Int {
        if let time = attributes["time"]?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
            let suffix = time.hasSuffix("ms") ? "ms" : time.hasSuffix("s") ? "s" : ""
            if !suffix.isEmpty, let amount = Double(time.dropLast(suffix.count)), amount.isFinite, amount >= 0 {
                return Int(min(maxBreak, amount * (suffix == "s" ? 1000 : 1)).rounded())
            }
        }
        switch attributes["strength"]?.lowercased() {
        case "none": return 0
        case "x-weak": return 50
        case "weak": return 90
        case "strong": return 250
        case "x-strong": return 400
        default: return 150
        }
    }
}

/// Remove decoder padding only next to a requested break. Keep quiet speech
/// and interior pauses, and bound the amount of audio held between callbacks.
public final class SpeechJoinTrimmer: @unchecked Sendable {
    private static let edgePaddingMilliseconds = 20
    private let threshold: Float
    private let keep: Int
    private let leadLimit: Int
    private let tailLimit: Int
    private var head: [Float]?
    private var tail: [Float]?
    private var heardTail = false

    public init(sampleRate: Int, volume: Float, leading: Bool, trailing: Bool) {
        threshold = max(1.0 / 32768, 0.003 * volume)
        keep = sampleRate * Self.edgePaddingMilliseconds / 1000
        leadLimit = sampleRate * 450 / 1000
        tailLimit = sampleRate
        head = leading ? [] : nil
        tail = trailing ? [] : nil
    }

    public func process(_ samples: [Float]) -> [Float] {
        var output = samples
        if let held = head {
            if let start = samples.firstIndex(where: { abs($0) > threshold }) {
                if held.count + start < leadLimit {
                    let pad = Array(held.suffix(keep)) + samples[..<start]
                    output = Array(pad.suffix(keep)) + samples[start...]
                } else {
                    output = held + samples
                }
            } else if held.count + samples.count < leadLimit {
                head?.append(contentsOf: samples)
                return []
            } else {
                output = held + samples
            }
            head = nil
        }
        guard let held = tail else { return output }
        if let last = output.lastIndex(where: { abs($0) > threshold }) {
            heardTail = true
            tail = Array(output.dropFirst(last + 1))
            return held + output[...last]
        }
        tail?.append(contentsOf: output)
        let excess = (tail?.count ?? 0) - tailLimit
        guard excess > 0, let tail else { return [] }
        let prefix = Array(tail.prefix(excess))
        self.tail?.removeFirst(excess)
        return prefix
    }

    public func finish() -> [Float] {
        if let head { return head }
        guard let tail else { return [] }
        return heardTail ? Array(tail.prefix(keep)) : tail
    }
}
