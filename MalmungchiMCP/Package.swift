// swift-tools-version: 6.1
import PackageDescription

let package = Package(
    name: "MalmungchiMCP",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "malmungchi-mcp", targets: ["malmungchi-mcp"]),
    ],
    dependencies: [
        .package(url: "https://github.com/modelcontextprotocol/swift-sdk.git", from: "0.12.1"),
    ],
    targets: [
        // 폴더를 읽는 규칙. MCP를 몰라서 따로 테스트할 수 있다.
        .target(name: "MalmungchiMCPCore"),
        .executableTarget(
            name: "malmungchi-mcp",
            dependencies: [
                "MalmungchiMCPCore",
                .product(name: "MCP", package: "swift-sdk"),
            ]
        ),
        .testTarget(name: "MalmungchiMCPCoreTests", dependencies: ["MalmungchiMCPCore"]),
    ]
)
