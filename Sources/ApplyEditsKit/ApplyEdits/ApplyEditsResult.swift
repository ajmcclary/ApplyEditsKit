import Foundation

/// How much of a request applied. Only a batch can be `partial` or `failed`; a
/// single edit that cannot be applied throws instead.
public enum ApplyEditsStatus: String, Equatable, Sendable {
	/// Every requested edit applied.
	case success
	/// Some batch operations applied and some did not. `ApplyEditsService.run`
	/// and `commit` write the ones that did.
	case partial
	/// No batch operation applied, so nothing is written.
	case failed
}

/// Size of the change shown in `ApplyEditsResult.diffChunks`.
public struct ApplyEditsStats: Equatable, Sendable {
	/// Lines changed, counting per chunk the larger of its added and removed
	/// lines, so replacing one line counts once.
	public let linesChanged: Int
	public let chunks: Int

	public init(linesChanged: Int, chunks: Int) {
		self.linesChanged = linesChanged
		self.chunks = chunks
	}
}

/// Added and removed lines, counted separately: replacing one line is one of each.
public struct ApplyEditsLineStats: Equatable {
	public let addedLines: Int
	public let deletedLines: Int

	public init(addedLines: Int, deletedLines: Int) {
		self.addedLines = addedLines
		self.deletedLines = deletedLines
	}
}

/// The outcome of computing an edit. It describes the computed text; whether that
/// text was written depends on the call that returned it (`ApplyEditsService.run`
/// and `commit` write, `prepare`, `preview` and `ApplyEditsEngine.apply` do not).
public struct ApplyEditsResult: Equatable, Sendable {
	/// The complete text of the file after the edits that applied, not just the
	/// changed part. Equal to the original when `status` is `.failed`.
	public let updatedText: String
	/// The change, for display. Line contents carry encoded indentation; use
	/// `DiffChunk.getChunkWithDecodedIndentation()` before showing them. Write
	/// `updatedText` rather than reconstructing the file from these.
	public let diffChunks: [DiffChunk]
	/// Unified diff when `ApplyEditsRequest.verbose` was set and an edit
	/// applied, otherwise `nil`. Empty if the edits left the text unchanged.
	/// Diffs do not distinguish line endings.
	public let unifiedDiff: String?
	/// Unified diff rendered for a compact display, or `nil` when the options
	/// excluded it or the text did not change. `unifiedDiffForToolCard(filePath:)`
	/// picks the best available diff.
	public let toolCardUnifiedDiff: String?
	/// `nil` when the text did not change.
	public let stats: ApplyEditsStats?
	/// Something the requester should be told even though the edit applied, such
	/// as similar blocks a `replaceAll` skipped or escapes that were decoded.
	/// Its wording is not stable.
	public let note: String?
	/// Whether `ApplyEditsService` created the file. Set by `run` and `commit`;
	/// `false` in a result that has not been committed.
	public let fileCreated: Bool
	/// For callers that track overwrites themselves, through
	/// `withFileMetadata(created:overwritten:)`. `ApplyEditsService` does not set
	/// it, so `false` does not mean an existing file was left alone.
	public let fileOverwritten: Bool
	public let editsRequested: Int
	public let editsApplied: Int
	/// Check this before treating a batch as done.
	public let status: ApplyEditsStatus
	/// One entry per batch operation, in request order. Always present when
	/// `status` is `.partial` or `.failed`; may be `nil` for a batch that fully
	/// applied without `verbose`. `nil` for the other modes.
	public let outcomes: [EditOutcome]?

	public init(
		updatedText: String,
		diffChunks: [DiffChunk],
		unifiedDiff: String?,
		toolCardUnifiedDiff: String?,
		stats: ApplyEditsStats?,
		note: String?,
		fileCreated: Bool,
		fileOverwritten: Bool,
		editsRequested: Int,
		editsApplied: Int,
		status: ApplyEditsStatus,
		outcomes: [EditOutcome]?
	) {
		self.updatedText = updatedText
		self.diffChunks = diffChunks
		self.unifiedDiff = unifiedDiff
		self.toolCardUnifiedDiff = toolCardUnifiedDiff
		self.stats = stats
		self.note = note
		self.fileCreated = fileCreated
		self.fileOverwritten = fileOverwritten
		self.editsRequested = editsRequested
		self.editsApplied = editsApplied
		self.status = status
		self.outcomes = outcomes
	}

	/// A copy with the two file flags replaced and everything else kept.
	public func withFileMetadata(created: Bool, overwritten: Bool) -> ApplyEditsResult {
		ApplyEditsResult(
			updatedText: updatedText,
			diffChunks: diffChunks,
			unifiedDiff: unifiedDiff,
			toolCardUnifiedDiff: toolCardUnifiedDiff,
			stats: stats,
			note: note,
			fileCreated: created,
			fileOverwritten: overwritten,
			editsRequested: editsRequested,
			editsApplied: editsApplied,
			status: status,
			outcomes: outcomes
		)
	}
}

public extension ApplyEditsResult {
	/// Lines added and removed by `diffChunks`, or `nil` when there are none.
	func toolCardLineStats() -> ApplyEditsLineStats? {
		guard !diffChunks.isEmpty else { return nil }
		var addedLines = 0
		var deletedLines = 0
		for chunk in diffChunks {
			for line in chunk.lines {
				switch line.type {
				case .addition:
					addedLines += 1
				case .removal:
					deletedLines += 1
				case .context:
					continue
				}
			}
		}
		return ApplyEditsLineStats(addedLines: addedLines, deletedLines: deletedLines)
	}

	/// The best available diff to display: `toolCardUnifiedDiff`, else
	/// `unifiedDiff`, else one built from `diffChunks`. `nil` when the text did
	/// not change. `filePath` is used only for the header of a diff built here.
	func unifiedDiffForToolCard(filePath: String) -> String? {
		if let toolCardUnifiedDiff, !toolCardUnifiedDiff.isEmpty {
			return toolCardUnifiedDiff
		}
		if let unifiedDiff, !unifiedDiff.isEmpty {
			return unifiedDiff
		}
		guard !diffChunks.isEmpty else { return nil }
		let decodedChunks = diffChunks.map { $0.getChunkWithDecodedIndentation() }
		return UnifiedDiffGenerator.buildFromEditChunks(
			filePath: filePath,
			chunks: decodedChunks,
			startLineBase: .zeroBased
		)
	}
}
