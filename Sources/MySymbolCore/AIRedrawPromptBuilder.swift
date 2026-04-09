import Foundation

public struct AIRedrawPromptBuilder: Sendable {
    public init() { }

    public func makePrompt(document: SVGDocument, symbol: GeneratedSymbol?) -> String {
        let resolvedSymbol = symbol ?? fallbackSymbol(for: document)
        let issueGuidance = makeIssueGuidance(from: resolvedSymbol.warnings)
        let issueSummary = makeIssueSummary(from: resolvedSymbol.warnings)
        let iconMeaning = makeIconMeaning(document: document, symbol: resolvedSymbol)

        return """
        You are an expert vector icon designer specializing in clean SVG artwork for Apple custom SF Symbols.

        Your task:
        Redraw the provided icon as a clean, monochrome SVG that is suitable for import into a custom SF Symbol workflow.

        Success criteria:
        - Preserve the icon's semantic meaning and overall silhouette.
        - Prioritize clarity at small sizes over perfect path fidelity.
        - Produce geometry that is simple, centered, balanced, and easy to align in a symbol grid.
        - Eliminate SVG features that are fragile or unsupported in a custom SF Symbol pipeline.

        Hard requirements:
        1. Return only the final SVG markup. Do not include Markdown, comments, or explanations.
        2. Use a square canvas with `viewBox="0 0 128 128"`.
        3. Only use these elements: `<svg>`, `<g>`, and `<path>`.
        4. Do not use `<use>`, `<defs>`, `<rect>`, `<circle>`, `<ellipse>`, `<line>`, `<polyline>`, `<polygon>`, `<text>`, `<image>`, `<mask>`, `<clipPath>`, `<filter>`, `<pattern>`, gradients, CSS, scripts, or external references.
        5. Do not use `stroke`. Convert all visual strokes into closed filled shapes.
        6. Use solid black fills only: `fill="#000000"`.
        7. Keep the icon visually centered with stable padding on all sides. Do not let the drawing touch the edges.
        8. Simplify decorative detail if needed so the icon remains legible at small sizes.
        9. Prefer fewer, cleaner paths over many fragmented paths.
        10. Make the final geometry closed and robust enough for a symbol-style rendering pipeline.

        Style direction:
        - Aim for an SF Symbols-adjacent visual language: calm, geometric, balanced, and readable.
        - Keep the main identifying features of the icon.
        - Use rounded, intentional forms where appropriate.
        - Avoid tiny cutouts, hairline features, and busy interior detail.

        Target icon:
        - Display name: \(resolvedSymbol.displayName)
        - Asset name: \(resolvedSymbol.assetName)
        - Intended meaning: \(iconMeaning)

        Current SVG issues to fix:
        \(issueSummary)

        Specific redraw guidance:
        \(issueGuidance)

        Source SVG:
        \(document.rawSVG)
        """
    }

    private func fallbackSymbol(for document: SVGDocument) -> GeneratedSymbol {
        let assetName = NameSanitizer.assetName(from: document.suggestedAssetName)
        return GeneratedSymbol(
            sourceURL: document.sourceURL,
            displayName: NameSanitizer.displayName(from: assetName),
            assetName: assetName,
            caseName: NameSanitizer.caseName(from: assetName),
            renderedSVG: nil,
            variants: [],
            warnings: document.analysis.issues,
            isExportable: document.analysis.hasVectorContent
        )
    }

    private func makeIconMeaning(document: SVGDocument, symbol: GeneratedSymbol) -> String {
        let name = document.sourceURL.deletingPathExtension().lastPathComponent
        let cleaned = NameSanitizer.displayName(from: NameSanitizer.assetName(from: name))
        if cleaned == symbol.displayName {
            return cleaned
        }
        return "\(symbol.displayName) (derived from \(cleaned))"
    }

    private func makeIssueSummary(from issues: [ConversionIssue]) -> String {
        guard issues.isEmpty == false else {
            return "- No explicit issues were detected, but you should still redraw into a simpler symbol-friendly structure."
        }

        return issues.map { issue in
            "- [\(issue.severity.rawValue.uppercased())] \(issue.message)"
        }.joined(separator: "\n")
    }

    private func makeIssueGuidance(from issues: [ConversionIssue]) -> String {
        let mapped = issues.compactMap(makeGuidance(for:))
        let unique = Array(NSOrderedSet(array: mapped)) as? [String] ?? mapped
        let defaults = [
            "- Redraw the icon from scratch instead of trying to preserve the original SVG structure.",
            "- Keep the fewest number of paths that still preserve the icon's identity.",
            "- Make the silhouette read clearly at toolbar and tab-bar sizes."
        ]
        return (unique.isEmpty ? defaults : unique + defaults).joined(separator: "\n")
    }

    private func makeGuidance(for issue: ConversionIssue) -> String? {
        switch issue.code {
        case "use-reference":
            return "- Inline all referenced geometry directly into the final paths. Do not use `<use>` or any reusable definitions."
        case "stroke-expanded":
            return "- Replace every stroked line with a filled closed outline. Do not use `stroke` in the final SVG."
        case "gradient-discarded", "paint-server-discarded":
            return "- Flatten all color or gradient treatment into a single solid silhouette that preserves the main readable shape."
        case "unsupported-element":
            if issue.message.localizedCaseInsensitiveContains("text") {
                return "- Convert any text-like meaning into vector icon shapes. Do not keep text in the final SVG."
            }
            return "- Remove unsupported SVG features and redraw them as plain filled paths."
        case "unsupported-attribute":
            return "- Avoid masks, clipping, and filter effects. Rebuild the icon so the final look comes from simple filled geometry only."
        case "alignment-review", "non-standard-aspect-ratio":
            return "- Recompose the icon into a centered, square-friendly composition with stable outer padding and a balanced visual center."
        case "dense-paths", "complex-geometry":
            return "- Simplify overlapping or fragmented geometry into larger, cleaner shapes that remain legible when scaled down."
        case "tiny-canvas":
            return "- Enlarge and normalize the icon conceptually before redrawing so small original source dimensions do not limit the final shape quality."
        default:
            return nil
        }
    }
}
