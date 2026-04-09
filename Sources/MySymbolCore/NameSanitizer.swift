import Foundation

public enum NameSanitizer {
    private static let swiftKeywords: Set<String> = [
        "associatedtype", "class", "deinit", "enum", "extension", "fileprivate", "func",
        "import", "init", "inout", "internal", "let", "open", "operator", "private",
        "protocol", "public", "rethrows", "static", "struct", "subscript", "typealias",
        "var", "break", "case", "continue", "default", "defer", "do", "else", "fallthrough",
        "for", "guard", "if", "in", "repeat", "return", "switch", "where", "while", "as",
        "Any", "catch", "false", "is", "nil", "super", "self", "Self", "throw", "throws",
        "true", "try"
    ]

    public static func packageName(from input: String) -> String {
        let tokens = tokenize(input)
        let joined = tokens.map(capitalizedToken).joined()
        return joined.isEmpty ? "GeneratedSymbolsPackage" : ensureIdentifier(joined, fallbackPrefix: "Package")
    }

    public static func assetName(from input: String) -> String {
        let tokens = tokenize(input).map { $0.lowercased() }
        let joined = tokens.joined(separator: ".")
        return joined.isEmpty ? "symbol.generated" : ensureAssetName(joined)
    }

    public static func caseName(from assetName: String) -> String {
        let tokens = tokenize(assetName)
        guard let first = tokens.first else { return "generatedSymbol" }
        let base = ([first.lowercased()] + tokens.dropFirst().map(capitalizedToken)).joined()
        let candidate = ensureIdentifier(base, fallbackPrefix: "symbol")
        return swiftKeywords.contains(candidate) ? "\(candidate)Symbol" : candidate
    }

    public static func displayName(from assetName: String) -> String {
        let tokens = tokenize(assetName)
        guard !tokens.isEmpty else { return "Generated Symbol" }
        return tokens.map(capitalizedToken).joined(separator: " ")
    }

    private static func tokenize(_ input: String) -> [String] {
        input
            .replacingOccurrences(of: ".svg", with: "", options: [.caseInsensitive, .anchored, .backwards])
            .split(whereSeparator: { !$0.isLetter && !$0.isNumber })
            .map(String.init)
            .filter { !$0.isEmpty }
    }

    private static func capitalizedToken(_ token: String) -> String {
        guard let first = token.first else { return token }
        return String(first).uppercased() + token.dropFirst().lowercased()
    }

    private static func ensureIdentifier(_ string: String, fallbackPrefix: String) -> String {
        let filtered = string.filter { $0.isLetter || $0.isNumber || $0 == "_" }
        guard !filtered.isEmpty else { return "\(fallbackPrefix)Generated" }
        guard let first = filtered.first, first.isNumber else { return filtered }
        return "\(fallbackPrefix)\(filtered)"
    }

    private static func ensureAssetName(_ string: String) -> String {
        let parts = string.split(separator: ".").map { part in
            let filtered = part.filter { $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" }
            return filtered.isEmpty ? "symbol" : filtered
        }
        let joined = parts.joined(separator: ".")
        guard let first = joined.first, first.isNumber else { return joined }
        return "symbol.\(joined)"
    }
}
