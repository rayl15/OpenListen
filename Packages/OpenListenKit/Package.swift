// swift-tools-version: 6.2
import PackageDescription

// OpenListen's brain: everything after a transcript exists. Model providers (on-device, local network,
// cloud), the second-brain memory, the voice-command agent and its connectors. No Bluetooth and no
// audio here: that lives in App/BeeKit. Builds on iOS 26 / macOS 26 so it can be developed and tested
// on a Mac without a Bee.
let package = Package(
    name: "OpenListenKit",
    platforms: [.iOS(.v26), .macOS(.v26)],
    products: [
        .library(name: "OpenListenAI", targets: ["OpenListenAI"]),
        .library(name: "OpenListenMemory", targets: ["OpenListenMemory"]),
        .library(name: "OpenListenAgent", targets: ["OpenListenAgent"]),
        .library(name: "OpenListenConnectors", targets: ["OpenListenConnectors"]),
        .library(name: "OpenListenLocal", targets: ["OpenListenLocal"]),
    ],
    dependencies: [
        // Open models on the iPhone's GPU (MLX). Pinned: the 3.x API still moves between releases.
        .package(url: "https://github.com/ml-explore/mlx-swift-lm", exact: "3.33.0"),
        .package(url: "https://github.com/huggingface/swift-transformers", from: "1.3.0"),
    ],
    targets: [
        // Chat types, providers (Apple on-device, OpenAI-compatible, Anthropic), privacy routing, summaries.
        .target(name: "OpenListenAI"),
        // The second brain: memories in SQLite with full-text search.
        .target(name: "OpenListenMemory", linkerSettings: [.linkedLibrary("sqlite3")]),
        // Wake phrase, the tool-calling loop and the confirmation gate.
        .target(name: "OpenListenAgent", dependencies: ["OpenListenAI", "OpenListenMemory"]),
        // Tools the agent can use: memory, Gmail, Calendar/Reminders, any MCP server.
        .target(name: "OpenListenConnectors", dependencies: ["OpenListenAI", "OpenListenAgent", "OpenListenMemory"]),
        // Open-weight models run on the phone with MLX (LFM3 1.7B first): download, load, chat with tools.
        // Its own target so the rest of the package (and its tests) builds without MLX.
        .target(name: "OpenListenLocal", dependencies: [
            "OpenListenAI",
            .product(name: "MLXLLM", package: "mlx-swift-lm"),
            .product(name: "MLXLMCommon", package: "mlx-swift-lm"),
            .product(name: "MLXHuggingFace", package: "mlx-swift-lm"),
            .product(name: "Tokenizers", package: "swift-transformers"),
        ]),
        // Runs a downloaded model for real (opt-in, see the test). Kept apart so the main tests stay fast.
        .testTarget(name: "OpenListenLocalTests", dependencies: ["OpenListenLocal", "OpenListenAI", "OpenListenAgent", "OpenListenConnectors"]),
        .testTarget(name: "OpenListenKitTests", dependencies: ["OpenListenAI", "OpenListenMemory", "OpenListenAgent", "OpenListenConnectors"]),
    ]
)
