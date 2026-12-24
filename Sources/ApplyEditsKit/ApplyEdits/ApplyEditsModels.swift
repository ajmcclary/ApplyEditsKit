import Foundation

/// What to do to the one file a request names.
///
/// `single` and `batch` share the same matching rules. A search must occur
/// exactly once unless `replaceAll` is set. It is tried literally first, then
/// as a block of whole lines ignoring indentation and trailing spaces or tabs,
/// provided the block's relative indentation agrees with the file's. There is
/// no similarity matching: anything else is "not found".
///
/// A literal match inserts the replacement verbatim, **including its line
/// endings**: a multi-line replacement written with `\n` puts `\n` endings in a
/// CRLF file. The exception is a search starting with `\n` that lands on a CRLF
/// pair: it takes the whole pair, and the replacement's line feeds are written
/// as CRLF. A whole-line match writes the replacement with the file's
/// prevailing ending and may re-indent it to fit. Text outside the match keeps
/// its bytes either way.
///
/// If a search containing backslash escapes (such as `\n`) occurs only once
/// decoded, the decoded form is used and `ApplyEditsResult.note` says so.
///
/// - Important: An empty search replaces the whole file. Reject empty searches
///   from untrusted input if that is not what you want.
public enum ApplyEditsMode: Equatable {
	/// Replaces the whole file with `newText`, verbatim. `onMissing` matters
	/// only when the file does not exist; an existing file is always replaced.
	case rewrite(newText: String, onMissing: OnMissing)
	/// Applies one search/replace. A search that is missing or ambiguous throws
	/// `ApplyEditsError.invalidParams`.
	case single(search: String, replace: String, replaceAll: Bool)
	/// Applies the operations in order, each to the text the previous ones
	/// produced. An operation that is missing or ambiguous fails on its own and
	/// the rest still apply, so check `ApplyEditsResult.status`. Operations
	/// repeating the same search without `replaceAll` take successive
	/// occurrences instead of being ambiguous. An empty array throws
	/// `ApplyEditsError.invalidParams`.
	case batch([ApplyEditsOperation])
}

/// One search/replace of an `ApplyEditsMode.batch`. See `ApplyEditsMode` for
/// how `search` is matched and how `replace` is written.
public struct ApplyEditsOperation: Equatable {
	public let search: String
	public let replace: String
	/// `true` replaces every match; `false` requires `search` to be unique,
	/// except when the batch repeats the same search.
	public let replaceAll: Bool

	public init(search: String, replace: String, replaceAll: Bool) {
		self.search = search
		self.replace = replace
		self.replaceAll = replaceAll
	}
}

/// What `ApplyEditsMode.rewrite` does when the file does not exist. The other
/// modes always need an existing file.
public enum OnMissing: String, Equatable {
	/// Throw `ApplyEditsError.invalidParams`.
	case error
	/// Create the file with the new text.
	case create
}

/// An edit to one file.
public struct ApplyEditsRequest: Equatable {
	/// Identifies the file to the `FileEditHost`, which receives it unchanged.
	/// The package does not resolve, normalize or authorize it, so what a
	/// relative path is relative to is the host's decision. It also appears in
	/// diff headers and error messages.
	public let path: String
	public let mode: ApplyEditsMode
	/// Whether to render `ApplyEditsResult.unifiedDiff` and to report
	/// `ApplyEditsResult.outcomes` for every batch. It never affects matching
	/// or the text written.
	public let verbose: Bool

	public init(path: String, mode: ApplyEditsMode, verbose: Bool) {
		self.path = path
		self.mode = mode
		self.verbose = verbose
	}

	/// Number of edits requested: the batch's size, or 1 for the other modes.
	public var editCount: Int {
		switch mode {
		case .rewrite, .single:
			return 1
		case .batch(let edits):
			return edits.count
		}
	}
}

/// Controls optional output that costs time to build. Options never affect
/// matching or the text written.
public struct ApplyEditsExecutionOptions: Equatable, Sendable {
	/// Whether to render `ApplyEditsResult.toolCardUnifiedDiff`.
	public let includeToolCardUnifiedDiff: Bool

	/// Renders the tool-card diff.
	public static let `default` = ApplyEditsExecutionOptions(includeToolCardUnifiedDiff: true)
	/// Skips the tool-card diff, for callers that will not display it. Despite
	/// the name it restricts nothing: access policy belongs to the
	/// `FileEditHost`.
	public static let delegateSandbox = ApplyEditsExecutionOptions(includeToolCardUnifiedDiff: false)
}

/// A request that could not be carried out. When `ApplyEditsService` throws
/// one, it has written nothing.
///
/// The associated message is meant for a person or a model to read; its wording
/// is not stable. Match the case to get it, because `localizedDescription` does
/// not include it.
public enum ApplyEditsError: Swift.Error, Equatable {
	/// The request does not fit the file: it is missing, the search was not
	/// found or is ambiguous, or the batch is empty. Correct the request before
	/// retrying.
	case invalidParams(String)
	/// Generated chunks could not be applied to the text. Reachable with a
	/// custom `DiffChunkGenerator` that returns chunks rather than the text.
	case internalError(String)
}
