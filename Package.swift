// swift-tools-version: 6.3
import Foundation
import PackageDescription

/// A first-party dependency. Beside a checkout of the dependency (both packages
/// checked out as git submodules of one repository, in one directory) this is
/// that checkout, so a build that also names it by path sees one location for
/// the package. Anywhere else (a clone of this repository alone, or this
/// package resolved by URL) it is the published release. Set
/// `KIT_DEPENDENCIES=url` to get the release in either case.
func firstParty(_ directory: String, _ release: Package.Dependency) -> Package.Dependency {
    let here = Context.packageDirectory
    let files = FileManager.default
    guard ProcessInfo.processInfo.environment["KIT_DEPENDENCIES"] != "url",
          files.fileExists(atPath: "\(here)/../../.gitmodules"),
          files.fileExists(atPath: "\(here)/../\(directory)/Package.swift")
    else { return release }
    return .package(path: "../\(directory)")
}

// ApplyEditsKit — port-based edit application and its deterministic
// diff/matching machinery.
//
// Promoted verbatim out of RepoPrompt's internal RepoPromptCore package
// (its ApplyEditsCore + ApplyEditsCSupport targets) as the third
// extraction of the migrate.md package map. RepoPromptCore's
// ApplyEditsCore target is now an @_exported re-export shim over this
// package (the AgentRuntimeKit / PromptAssemblyKit promotion precedent).
//
// Scope: the port-free apply_edits engine and service (ApplyEditsEngine,
// ApplyEditsService) with their request/result value models and error
// vocabulary; the engine's seam protocols (DiffChunkGenerator,
// DiffChunkApplier, UnifiedDiffRendering) plus the narrow FileEditHost
// file-I/O port the host application adapts; the deterministic diffing
// machinery (DiffChunk/DiffLine, DiffGenerationUtility, DiffApplicator,
// DiffBatchGenerator, DiffParserUtils, UnifiedDiffGenerator, FileChange/
// ChangeManager/ChangeApplier, FileAction); escape decoding and
// indentation correction (EscapeDecoder, ApplyEditsEscapeFallback,
// IndentCorrectionUtility, OptimalLineFinderUtility); the EditFlowPerf
// signpost instrumentation; and the ApplyEditsCSupport C target (the
// repo_* string helpers the Swift String bridge rides). Deliberately OUT
// of scope: SwiftUI/AppKit and view models, workspace authorization/
// sandbox policy and concrete filesystem ownership (WorkspaceFileEditHost
// and SandboxFileEditHost stay app-side behind the FileEditHost port),
// MCP server orchestration, provider transports, prompts, persistence,
// and app settings.
//
// One package dependency: WorkspaceKit. The ApplyEditsCSupport C target
// declares repo_levenshtein_distance / repo_dice_coefficient /
// repo_longest_common_subsequence / repo_similarity_score in its public
// header, but their definitions live in WorkspaceKit's WorkspaceKitCSupport
// (repo_similarity.c — WorkspaceKit adoption slice 4); the symbols link in
// via the product dependency. Re-defining them here would create duplicate
// link symbols for any consumer that links both packages, so the edge is
// load-bearing, not incidental.
//
// Language mode: Swift 6 (migrated 2026-07-25 from the Swift 5 mode the
// promotion carried over). Every Swift target and the test target apply
// the shared `swiftSettings` below; the ApplyEditsCSupport C target takes
// no language mode (the setting is Swift-only).
//
// Platform floor: macOS 27 ONLY — macOS-only is a deliberate divergence
// from the AgentRuntimeKit / PromptAssemblyKit macOS + iOS precedent.
// Those kits are dependency-free; this one links WorkspaceKit's umbrella
// product, whose FSEvents-backed filesystem target does not compile for
// iOS (verified 2026-07-24: a generic/platform=iOS build fails inside
// WorkspaceKit, not in this package; WorkspaceKit 0.1.0-beta.10 has since
// dropped its iOS declaration outright). Claiming an iOS floor here would
// be unprovable; RepoPromptCore, the only consumer, is macOS-only anyway.
// The floor is spelled as a string because `.macOS(.v27)` requires
// tools-version 6.4 and this manifest stays at 6.0.
let swiftSettings: [SwiftSetting] = [
    .swiftLanguageMode(.v6),
    .enableExperimentalFeature("StrictConcurrency")
]

let package = Package(
    name: "ApplyEditsKit",
    platforms: [
        .macOS("27.0")
    ],
    products: [
        // Bundles both targets: consumers import ApplyEditsKit for the
        // Swift engine and may import ApplyEditsCSupport directly for the
        // repo_* C declarations (RepoPrompt's remaining direct C callers
        // do exactly that through its CoreExports umbrella).
        .library(name: "ApplyEditsKit", targets: ["ApplyEditsKit", "ApplyEditsCSupport"])
    ],
    dependencies: [
        // Supplies the repo_* similarity-function definitions linked by
        // ApplyEditsCSupport (see header comment). Prerelease lower bound
        // named explicitly (SwiftPM only resolves prerelease tags when the
        // requirement names one — ProcessKit rule).
        firstParty(
            "WorkspaceKit",
            .package(url: "https://github.com/ajmcclary/WorkspaceKit.git", .upToNextMinor(from: "0.1.0-beta.15"))
        )
    ],
    targets: [
        .target(
            name: "ApplyEditsKit",
            dependencies: ["ApplyEditsCSupport"],
            swiftSettings: swiftSettings
        ),
        // High-performance C string helpers (repo_* — indentation
        // encode/decode, escaping, line splitting, canonical keys,
        // fnv1a hashing, fuzzy space matching, chat-content parsing).
        // Four similarity functions are declared here but defined in
        // WorkspaceKitCSupport; the WorkspaceKit product dependency
        // links them in.
        .target(
            name: "ApplyEditsCSupport",
            dependencies: [.product(name: "WorkspaceKit", package: "WorkspaceKit")]
        ),
        .testTarget(
            name: "ApplyEditsKitTests",
            dependencies: ["ApplyEditsKit"],
            swiftSettings: swiftSettings
        )
    ]
)
