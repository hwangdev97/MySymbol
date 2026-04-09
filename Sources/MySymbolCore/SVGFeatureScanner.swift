import Foundation

public enum SVGFeatureScanner {
    public static func scan(data: Data) -> SVGAnalysis {
        let delegate = ScannerDelegate()
        let parser = XMLParser(data: data)
        parser.delegate = delegate
        parser.shouldProcessNamespaces = false
        parser.shouldReportNamespacePrefixes = false
        parser.shouldResolveExternalEntities = false

        if parser.parse() == false {
            delegate.append(
                ConversionIssue(
                    severity: .error,
                    code: "parser-error",
                    message: parser.parserError?.localizedDescription ?? "Failed to parse SVG.",
                    sourceElementID: nil,
                    autoFixed: false
                )
            )
        }

        return delegate.makeAnalysis()
    }
}

private final class ScannerDelegate: NSObject, XMLParserDelegate {
    private let vectorElements: Set<String> = ["path", "rect", "circle", "ellipse", "line", "polyline", "polygon"]
    private let unsupportedElements: Set<String> = [
        "animate", "animateMotion", "animateTransform", "foreignObject", "image",
        "mask", "pattern", "text", "textPath"
    ]
    private let unsupportedAttributes: [String: String] = [
        "clip-path": "clip-path is not preserved in the generated symbol.",
        "filter": "Filters are not preserved in the generated symbol.",
        "mask": "Masks are not preserved in the generated symbol."
    ]

    private var issueSet = Set<ConversionIssue>()
    private var elementCounts: [String: Int] = [:]
    private var canvasSize: SVGCanvasSize?
    private var vectorCount = 0

    func append(_ issue: ConversionIssue) {
        issueSet.insert(issue)
    }

    func parser(
        _ parser: XMLParser,
        didStartElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?,
        attributes attributeDict: [String: String] = [:]
    ) {
        let name = elementName.lowercased()
        elementCounts[name, default: 0] += 1

        if name == "svg" {
            canvasSize = parseCanvasSize(from: attributeDict) ?? canvasSize
        }

        if vectorElements.contains(name) {
            vectorCount += 1
        }

        if unsupportedElements.contains(name) {
            append(
                ConversionIssue(
                    severity: .warning,
                    code: "unsupported-element",
                    message: "\(name) is not preserved in monochrome symbol export.",
                    sourceElementID: attributeDict["id"],
                    autoFixed: false
                )
            )
        }

        if name == "lineargradient" || name == "radialgradient" {
            append(
                ConversionIssue(
                    severity: .warning,
                    code: "gradient-discarded",
                    message: "Gradient color information is discarded during monochrome symbol generation.",
                    sourceElementID: attributeDict["id"],
                    autoFixed: true
                )
            )
        }

        if let stroke = attributeDict["stroke"], stroke.lowercased() != "none" {
            append(
                ConversionIssue(
                    severity: .info,
                    code: "stroke-expanded",
                    message: "Stroke content will be expanded into filled outlines.",
                    sourceElementID: attributeDict["id"],
                    autoFixed: true
                )
            )
        }

        if attributeDict["style"]?.contains("stroke:") == true {
            append(
                ConversionIssue(
                    severity: .info,
                    code: "stroke-expanded",
                    message: "Stroke content declared in CSS style will be expanded into filled outlines.",
                    sourceElementID: attributeDict["id"],
                    autoFixed: true
                )
            )
        }

        if name == "use" {
            append(
                ConversionIssue(
                    severity: .warning,
                    code: "use-reference",
                    message: "Referenced content is best-effort and should be visually reviewed after export.",
                    sourceElementID: attributeDict["id"],
                    autoFixed: false
                )
            )
        }

        if let fill = attributeDict["fill"], fill.contains("url(") {
            append(
                ConversionIssue(
                    severity: .warning,
                    code: "paint-server-discarded",
                    message: "Paint server fills are flattened to monochrome silhouettes.",
                    sourceElementID: attributeDict["id"],
                    autoFixed: true
                )
            )
        }

        for (attribute, message) in unsupportedAttributes where attributeDict[attribute] != nil {
            append(
                ConversionIssue(
                    severity: .warning,
                    code: "unsupported-attribute",
                    message: message,
                    sourceElementID: attributeDict["id"],
                    autoFixed: false
                )
            )
        }
    }

    func makeAnalysis() -> SVGAnalysis {
        var issues = Array(issueSet)
        issues.sort { lhs, rhs in
            if lhs.severity == rhs.severity {
                return lhs.message < rhs.message
            }
            return severityRank(lhs.severity) > severityRank(rhs.severity)
        }

        if vectorCount == 0 {
            issues.append(
                ConversionIssue(
                    severity: .error,
                    code: "no-vector-content",
                    message: "No supported vector primitives were found in this SVG.",
                    autoFixed: false
                )
            )
        }

        if let canvasSize {
            let ratio = canvasSize.aspectRatio
            if ratio > 2.0 || ratio < 0.5 {
                issues.append(
                    ConversionIssue(
                        severity: .warning,
                        code: "non-standard-aspect-ratio",
                        message: "The SVG aspect ratio is unusual for symbol alignment and may need visual review.",
                        autoFixed: false
                    )
                )
            }
            if canvasSize.width < 16 || canvasSize.height < 16 {
                issues.append(
                    ConversionIssue(
                        severity: .warning,
                        code: "tiny-canvas",
                        message: "Very small canvas sizes often need manual simplification before symbol export.",
                        autoFixed: false
                    )
                )
            }
        } else {
            issues.append(
                ConversionIssue(
                    severity: .warning,
                    code: "missing-canvas",
                    message: "The SVG is missing an explicit width/height or viewBox. Export will rely on parser defaults.",
                    autoFixed: false
                )
            )
        }

        let complexity = vectorCount + (elementCounts["g"] ?? 0)
        if complexity > 150 {
            issues.append(
                ConversionIssue(
                    severity: .warning,
                    code: "complex-geometry",
                    message: "This SVG is complex and should be visually reviewed after symbol generation.",
                    autoFixed: false
                )
            )
        }

        return SVGAnalysis(
            canvasSize: canvasSize,
            elementCounts: elementCounts,
            issues: uniqueIssues(issues),
            hasVectorContent: vectorCount > 0
        )
    }

    private func parseCanvasSize(from attributes: [String: String]) -> SVGCanvasSize? {
        if let viewBox = attributes["viewBox"] ?? attributes["viewbox"] {
            let parts = viewBox
                .split(whereSeparator: { $0 == "," || $0.isWhitespace })
                .compactMap { Double($0) }
            if parts.count == 4 {
                return SVGCanvasSize(width: max(parts[2], 0), height: max(parts[3], 0))
            }
        }

        guard
            let width = attributes["width"].flatMap(parseScalar),
            let height = attributes["height"].flatMap(parseScalar)
        else {
            return nil
        }
        return SVGCanvasSize(width: width, height: height)
    }

    private func parseScalar(_ value: String) -> Double? {
        let cleaned = value.trimmingCharacters(in: .whitespacesAndNewlines)
        let allowed = cleaned.prefix { $0.isNumber || $0 == "." || $0 == "-" }
        return Double(String(allowed))
    }

    private func severityRank(_ severity: ConversionIssue.Severity) -> Int {
        switch severity {
        case .error: return 3
        case .warning: return 2
        case .info: return 1
        }
    }

    private func uniqueIssues(_ issues: [ConversionIssue]) -> [ConversionIssue] {
        var seen = Set<ConversionIssue>()
        return issues.filter { seen.insert($0).inserted }
    }
}
