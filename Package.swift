// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "MarkyMcMarkface",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "MarkyMcMarkface", targets: ["MarkyMcMarkface"])
    ],
    dependencies: [
        .package(url: "https://github.com/gonzalezreal/swift-markdown-ui", from: "2.4.0"),
        .package(url: "https://github.com/kyle-n/HighlightedTextEditor", from: "2.1.0")
    ],
    targets: [
        .executableTarget(
            name: "MarkyMcMarkface",
            dependencies: [
                .product(name: "MarkdownUI", package: "swift-markdown-ui"),
                .product(name: "HighlightedTextEditor", package: "HighlightedTextEditor")
            ],
            path: "MarkyMcMarkface"
        )
    ]
)
