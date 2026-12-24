import ApplyEditsKit
import Foundation
import XCTest

/// Runs the README's on-disk example through the public API only (no
/// `@testable`) and compares the file's bytes. Keep the calls in step with
/// "Files on disk, ambiguous searches and partial batches" in README.md.
final class ApplyEditsReadmeExampleTests: XCTestCase {
	private struct DirectoryHost: FileEditHost {
		let root: URL

		func fileExists(path: String) async -> Bool {
			FileManager.default.fileExists(atPath: root.appendingPathComponent(path).path)
		}

		func readText(path: String) async throws -> String {
			let data = try Data(contentsOf: root.appendingPathComponent(path))
			guard let text = String(validating: data, as: UTF8.self) else {
				throw CocoaError(.fileReadInapplicableStringEncoding)
			}
			return text
		}

		func writeText(path: String, content: String, overwrite: Bool) async throws {
			try Data(content.utf8).write(
				to: root.appendingPathComponent(path),
				options: overwrite ? .atomic : .withoutOverwriting
			)
		}
	}

	private let menu = "café ☕️\r\nprice: 3\r\ncafé ☕️\r\nprice: 3\r\ntotal: 6\r\n"
	private let ambiguousSearch = "café ☕️\nprice: 3"

	/// Writes `menu` to `menu.txt` in a new temporary directory.
	private func makeService() throws -> (service: ApplyEditsService, file: URL) {
		let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
		try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
		addTeardownBlock { try FileManager.default.removeItem(at: root) }
		let file = root.appendingPathComponent("menu.txt")
		try Data(menu.utf8).write(to: file)
		return (ApplyEditsService(engine: .default, host: DirectoryHost(root: root)), file)
	}

	func testReadmeExampleWritesOnlyTheEditsThatApplied() async throws {
		let (service, file) = try makeService()

		let edited = try await service.run(ApplyEditsRequest(
			path: "menu.txt",
			mode: .single(search: "total: 6", replace: "total: 7", replaceAll: false),
			verbose: false
		))
		XCTAssertEqual(edited.status, .success)
		XCTAssertEqual(edited.editsApplied, 1)
		let afterSingle = Data(menu.replacingOccurrences(of: "total: 6", with: "total: 7").utf8)
		XCTAssertEqual(try Data(contentsOf: file), afterSingle)

		let prepared = try await service.prepare(ApplyEditsRequest(
			path: "menu.txt",
			mode: .batch([
				ApplyEditsOperation(search: ambiguousSearch, replace: "café ☕️\nprice: 4", replaceAll: false),
				ApplyEditsOperation(search: "total: 7", replace: "total: 8", replaceAll: false)
			]),
			verbose: false
		))
		XCTAssertEqual(prepared.result.status, .partial)
		XCTAssertEqual(prepared.result.editsRequested, 2)
		XCTAssertEqual(prepared.result.editsApplied, 1)
		// The outcomes are reported although the request is not verbose.
		let outcomes = try XCTUnwrap(prepared.result.outcomes)
		XCTAssertEqual(outcomes.map(\.index), [0, 1])
		XCTAssertEqual(outcomes.map(\.status), ["failed", "success"])
		XCTAssertTrue(outcomes[0].error?.contains("multiple locations") == true, outcomes[0].error ?? "nil")
		XCTAssertNil(outcomes[1].error)
		XCTAssertEqual(try Data(contentsOf: file), afterSingle, "prepare must not write")

		let committed = try await service.commit(prepared)
		XCTAssertEqual(committed.status, .partial)
		XCTAssertEqual(
			try Data(contentsOf: file),
			Data(menu.replacingOccurrences(of: "total: 6", with: "total: 8").utf8)
		)
	}

	func testAmbiguousSingleEditInACRLFFileThrowsAndLeavesTheBytesAlone() async throws {
		let (service, file) = try makeService()

		await XCTAssertThrowsErrorAsync(try await service.run(ApplyEditsRequest(
			path: "menu.txt",
			mode: .single(search: self.ambiguousSearch, replace: "tea", replaceAll: false),
			verbose: false
		))) { error in
			guard case ApplyEditsError.invalidParams(let message) = error else {
				return XCTFail("Expected invalidParams, got \(error)")
			}
			XCTAssertTrue(message.contains("multiple locations"), message)
		}
		XCTAssertEqual(try Data(contentsOf: file), Data(menu.utf8))
	}
}
