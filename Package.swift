// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "MySymbol",
    platforms: [
        .macOS("26.0")
    ],
    products: [
        .library(name: "MySymbolCore", targets: ["MySymbolCore"]),
        .executable(name: "mysymbol", targets: ["MySymbolCLI"]),
        .executable(name: "MySymbolApp", targets: ["MySymbolApp"])
    ],
    dependencies: [
        .package(url: "https://github.com/swhitty/SwiftDraw.git", revision: "6238058a5ccff7f99c3f39be0a78f2f0895aa93a")
    ],
    targets: [
        .target(
            name: "MySymbolCore",
            dependencies: [
                .product(name: "SwiftDraw", package: "SwiftDraw")
            ]
        ),
        .executableTarget(
            name: "MySymbolCLI",
            dependencies: ["MySymbolCore"]
        ),
        .executableTarget(
            name: "MySymbolApp",
            dependencies: [
                "MySymbolCore",
                .product(name: "SwiftDraw", package: "SwiftDraw")
            ]
        ),
        .testTarget(
            name: "MySymbolCoreTests",
            dependencies: ["MySymbolCore"],
            resources: [
                .copy("Fixtures")
            ]
        )
    ]
)
