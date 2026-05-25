import Foundation

struct TextChunker {
    let maxCharacters: Int

    init(maxCharacters: Int = 800) {
        self.maxCharacters = maxCharacters
    }

    func chunks(from text: String) -> [String] {
        let normalized = text
            .replacingOccurrences(of: "\r\n", with: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        guard !normalized.isEmpty else { return [] }

        let paragraphs = normalized
            .components(separatedBy: CharacterSet.newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        var result: [String] = []
        var current = ""

        for paragraph in paragraphs {
            for sentence in splitSentences(paragraph) {
                append(sentence, to: &current, result: &result)
            }
        }

        if !current.isEmpty {
            result.append(current)
        }
        return result
    }

    private func append(_ text: String, to current: inout String, result: inout [String]) {
        if text.count > maxCharacters {
            if !current.isEmpty {
                result.append(current)
                current = ""
            }
            result.append(contentsOf: hardSplit(text))
            return
        }

        if current.isEmpty {
            current = text
            return
        }

        if current.count + text.count + 1 <= maxCharacters {
            current += " " + text
        } else {
            result.append(current)
            current = text
        }
    }

    private func splitSentences(_ text: String) -> [String] {
        let delimiters = CharacterSet(charactersIn: "。！？!?；;")
        var sentences: [String] = []
        var start = text.startIndex

        for index in text.indices where String(text[index]).rangeOfCharacter(from: delimiters) != nil {
            let end = text.index(after: index)
            let sentence = String(text[start..<end]).trimmingCharacters(in: .whitespacesAndNewlines)
            if !sentence.isEmpty {
                sentences.append(sentence)
            }
            start = end
        }

        if start < text.endIndex {
            let tail = String(text[start...]).trimmingCharacters(in: .whitespacesAndNewlines)
            if !tail.isEmpty {
                sentences.append(tail)
            }
        }

        return sentences.isEmpty ? [text] : sentences
    }

    private func hardSplit(_ text: String) -> [String] {
        var chunks: [String] = []
        var start = text.startIndex
        while start < text.endIndex {
            let end = text.index(start, offsetBy: maxCharacters, limitedBy: text.endIndex) ?? text.endIndex
            chunks.append(String(text[start..<end]))
            start = end
        }
        return chunks
    }
}
