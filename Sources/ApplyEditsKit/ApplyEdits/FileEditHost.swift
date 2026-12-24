import Foundation

/// The storage an `ApplyEditsService` edits, implemented by your application.
///
/// Paths arrive exactly as given in `ApplyEditsRequest.path`. The host decides
/// what they are relative to and must refuse any it does not allow. Methods are
/// async so that an actor can implement them.
public protocol FileEditHost {
	/// Whether there is a file to edit at `path`. This cannot throw: returning
	/// `false` for a path you refuse lets a creating rewrite go on to
	/// `writeText`, so enforce access there as well.
	func fileExists(path: String) async -> Bool
	/// Returns the file's complete text. The edited text is written back whole,
	/// so anything changed here, such as normalized line endings, a dropped byte
	/// order mark or replaced invalid UTF-8, is changed in the file too. Throw
	/// if the file cannot be decoded without loss.
	func readText(path: String) async throws -> String
	/// Stores `content`, the complete new text, without altering it. When
	/// `overwrite` is `false` the edit creates the file: throw rather than
	/// replace one that has appeared. The service does not undo a failed write,
	/// so write atomically if a partly written file would be a problem.
	func writeText(path: String, content: String, overwrite: Bool) async throws
}
