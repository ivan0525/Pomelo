import Foundation

public enum ReleaseNotesBlock: Equatable, Sendable {
    case heading(level: Int, text: String)
    case paragraph(text: String)
    case bulletItem(indent: Int, text: String)
    case orderedItem(indent: Int, number: Int, text: String)
    case blockquote(text: String)
    case codeBlock(language: String?, code: String)
    case thematicBreak
}

/// Lightweight CommonMark/GFM block parser tailored for GitHub Release notes.
/// Inline formatting (bold, italic, inline code, links, strikethrough) is left
/// intact for `AttributedString(markdown:)` so zero external dependencies are needed.
public enum ReleaseNotesMarkdownParser: Sendable {
    public static func parse(_ raw: String) -> [ReleaseNotesBlock] {
        let normalized = raw
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
        let lines = normalized.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)

        var blocks: [ReleaseNotesBlock] = []
        var index = 0

        while index < lines.count {
            let line = lines[index]
            let trimmed = line.trimmingCharacters(in: .whitespaces)

            if trimmed.isEmpty {
                index += 1
                continue
            }

            if let fence = parseFenceOpen(trimmed) {
                var codeLines: [String] = []
                index += 1
                while index < lines.count {
                    let candidate = lines[index].trimmingCharacters(in: .whitespaces)
                    if isFenceClose(candidate, marker: fence.marker, minLength: fence.length) {
                        index += 1
                        break
                    }
                    codeLines.append(lines[index])
                    index += 1
                }
                blocks.append(.codeBlock(language: fence.language, code: codeLines.joined(separator: "\n")))
                continue
            }

            if isThematicBreak(trimmed) {
                blocks.append(.thematicBreak)
                index += 1
                continue
            }

            if let heading = parseHeading(trimmed) {
                blocks.append(.heading(level: heading.level, text: heading.text))
                index += 1
                continue
            }

            if trimmed.hasPrefix(">") {
                var quoteLines: [String] = []
                while index < lines.count {
                    let qTrimmed = lines[index].trimmingCharacters(in: .whitespaces)
                    guard qTrimmed.hasPrefix(">") else { break }
                    var content = String(qTrimmed.dropFirst())
                    if content.hasPrefix(" ") {
                        content.removeFirst()
                    }
                    quoteLines.append(content)
                    index += 1
                }
                let joined = quoteLines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
                if !joined.isEmpty {
                    blocks.append(.blockquote(text: joined))
                }
                continue
            }

            if let bullet = parseBulletItem(line) {
                var parts = [bullet.text]
                index += 1
                while index < lines.count {
                    let next = lines[index]
                    let nextTrimmed = next.trimmingCharacters(in: .whitespaces)
                    if nextTrimmed.isEmpty
                        || isBlockStarter(next, trimmed: nextTrimmed)
                        || leadingSpaces(next) < bullet.contentColumn {
                        break
                    }
                    parts.append(nextTrimmed)
                    index += 1
                }
                blocks.append(.bulletItem(indent: bullet.indentLevel, text: parts.joined(separator: " ")))
                continue
            }

            if let ordered = parseOrderedItem(line) {
                var parts = [ordered.text]
                index += 1
                while index < lines.count {
                    let next = lines[index]
                    let nextTrimmed = next.trimmingCharacters(in: .whitespaces)
                    if nextTrimmed.isEmpty
                        || isBlockStarter(next, trimmed: nextTrimmed)
                        || leadingSpaces(next) < ordered.contentColumn {
                        break
                    }
                    parts.append(nextTrimmed)
                    index += 1
                }
                blocks.append(.orderedItem(indent: ordered.indentLevel, number: ordered.number, text: parts.joined(separator: " ")))
                continue
            }

            var paraLines = [trimmed]
            index += 1
            while index < lines.count {
                let next = lines[index]
                let nextTrimmed = next.trimmingCharacters(in: .whitespaces)
                if nextTrimmed.isEmpty || isBlockStarter(next, trimmed: nextTrimmed) {
                    break
                }
                paraLines.append(nextTrimmed)
                index += 1
            }
            blocks.append(.paragraph(text: paraLines.joined(separator: "\n")))
        }

        // Trim leading/trailing dividers commonly left over from CHANGELOG.md section separators.
        while blocks.first == .thematicBreak {
            blocks.removeFirst()
        }
        while blocks.last == .thematicBreak {
            blocks.removeLast()
        }
        return blocks
    }

    private static func isBlockStarter(_ line: String, trimmed: String) -> Bool {
        trimmed.hasPrefix(">")
            || parseFenceOpen(trimmed) != nil
            || isThematicBreak(trimmed)
            || parseHeading(trimmed) != nil
            || parseBulletItem(line) != nil
            || parseOrderedItem(line) != nil
    }

    private static func leadingSpaces(_ line: String) -> Int {
        var count = 0
        for ch in line {
            if ch == " " {
                count += 1
            } else if ch == "\t" {
                count += 2
            } else {
                break
            }
        }
        return count
    }

    private static func parseFenceOpen(_ trimmed: String) -> (marker: Character, length: Int, language: String?)? {
        guard let first = trimmed.first, first == "`" || first == "~" else { return nil }
        let count = trimmed.prefix(while: { $0 == first }).count
        guard count >= 3 else { return nil }
        let rest = String(trimmed.dropFirst(count)).trimmingCharacters(in: .whitespaces)
        if first == "`" && rest.contains("`") {
            return nil
        }
        return (first, count, rest.isEmpty ? nil : rest)
    }

    private static func isFenceClose(_ trimmed: String, marker: Character, minLength: Int) -> Bool {
        guard let first = trimmed.first, first == marker else { return false }
        let count = trimmed.prefix(while: { $0 == marker }).count
        return count >= minLength && trimmed.dropFirst(count).trimmingCharacters(in: .whitespaces).isEmpty
    }

    private static func isThematicBreak(_ trimmed: String) -> Bool {
        let stripped = trimmed.filter { !$0.isWhitespace }
        guard stripped.count >= 3, let first = stripped.first else { return false }
        guard first == "-" || first == "*" || first == "_" else { return false }
        return stripped.allSatisfy { $0 == first }
    }

    private static func parseHeading(_ trimmed: String) -> (level: Int, text: String)? {
        let hashes = trimmed.prefix(while: { $0 == "#" }).count
        guard (1...6).contains(hashes) else { return nil }
        let remainder = trimmed.dropFirst(hashes)
        guard remainder.first == " " || remainder.first == "\t" else { return nil }
        var text = remainder.trimmingCharacters(in: .whitespaces)
        // Strip optional closing ATX hashes only when preceded by whitespace (CommonMark).
        var probe = text[...]
        while probe.last == "#" {
            probe = probe.dropLast()
        }
        if probe.count < text.count && (probe.isEmpty || probe.last == " " || probe.last == "\t") {
            text = String(probe).trimmingCharacters(in: .whitespaces)
        }
        guard !text.isEmpty else { return nil }
        return (hashes, text)
    }

    private static func parseBulletItem(_ line: String) -> (indentLevel: Int, contentColumn: Int, text: String)? {
        let spaces = leadingSpaces(line)
        let afterIndent = line.drop(while: { $0 == " " || $0 == "\t" })
        guard let marker = afterIndent.first, marker == "-" || marker == "*" || marker == "+" else {
            return nil
        }
        let afterMarker = afterIndent.dropFirst()
        guard afterMarker.first == " " || afterMarker.first == "\t" else { return nil }
        let text = afterMarker.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return nil }
        return (min(spaces / 2, 4), spaces + 2, text)
    }

    private static func parseOrderedItem(_ line: String) -> (indentLevel: Int, number: Int, contentColumn: Int, text: String)? {
        let spaces = leadingSpaces(line)
        let afterIndent = line.drop(while: { $0 == " " || $0 == "\t" })
        let digits = afterIndent.prefix(while: { $0.isASCII && $0.isNumber })
        guard !digits.isEmpty, digits.count <= 9, let number = Int(digits) else { return nil }
        let afterDigits = afterIndent.dropFirst(digits.count)
        guard let delim = afterDigits.first, delim == "." || delim == ")" else { return nil }
        let afterDelim = afterDigits.dropFirst()
        guard afterDelim.first == " " || afterDelim.first == "\t" else { return nil }
        let text = afterDelim.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return nil }
        return (min(spaces / 2, 4), number, spaces + digits.count + 2, text)
    }
}
