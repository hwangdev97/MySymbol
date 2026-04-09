# MySymbol

`MySymbol` is a macOS-first toolchain for turning SVG input into custom SF Symbol assets and packaging the result as a Swift Package.

Products:

- `MySymbolCore`: import, analyze, canonicalize, export
- `mysymbol`: CLI for batch processing
- `MySymbolApp`: SwiftUI macOS app for interactive workflows

The generated package contains:

- `Symbols.xcassets/*.symbolset`
- `conversion-report.json`
- a typed `AppSymbol` API for SwiftUI, UIKit, and AppKit
