/// How large a word or sentence can be shown: a single word is the hero of the screen, a sentence has to stay readable.
public enum DisplaySize {
    /// Fraction of the largest size (0…1) for `text`, from its length and its longest word.
    public static func factor(for text: String) -> Double {
        let byLength: Double = switch text.count {
        case ...12: 1
        case ...20: 0.75
        case ...45: 0.58
        case ...110: 0.46
        default: 0.38
        }
        let longestWord = text.split(whereSeparator: \.isWhitespace).map(\.count).max() ?? 0
        let byWord: Double = switch longestWord {
        case ...12: 1
        case ...16: 0.7
        case ...22: 0.52
        default: 0.4
        }
        return min(byLength, byWord)
    }
}
