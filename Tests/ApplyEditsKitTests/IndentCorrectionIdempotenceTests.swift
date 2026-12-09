import XCTest
@testable import ApplyEditsKit

/// `reIndentUsingSearchBlock` applied to its own output must change nothing:
/// correct(correct(x)) == correct(x).
final class IndentCorrectionIdempotenceTests: XCTestCase {

	/// The search block sits one level (2 spaces) deeper than the file, and the
	/// snippet, written in the search block's frame, carries whitespace leaked
	/// after its tags. One shift by the old/search offset leaves it short of the
	/// file, and a second call used to shift it again.
	func testSecondPassChangesNothing_spaceFileWithLeakedWhitespace() {
		let oldBlock = [
			"<s4>a0", "<s6>a1", "<s8>a2", "<s6>a3", "<s6>a4", "<s6>a5", "<s4>a6",
			"<s2>a7", "<s2>a8", "<s2>a9", "<s0>a10", "<s0>a11", "<s0>a12", "<s2>a13", "<s2>a14"
		]
		let searchBlock = [
			"<s6> b0", "<s8>b1", "<s10>b2", "<s8>b3", "<s8>b4", "<s8>b5", "<s8>b6",
			"<s4>b7", "<s4>b8", "<s4>b9", "<s2>b10", "<s2>b11", "<s2>b12", "<s4>b13", "<s4>b14"
		]
		let snippet = [
			"<s6>  c0", "<t2>\tc1", "<s10>  c2", "<s8>  c3", "<t2>  c4", "<s8>  c5", "<s8>c6",
			"<s4>c7", "<s4>  c8", "<s4> c9", "<s2>c10", "<s2> c11", "<s2>c12", "<s4>  c13", "<t1>  c14"
		]

		let once = IndentCorrectionUtility.reIndentUsingSearchBlock(
			oldBlock: oldBlock, searchBlock: searchBlock, newSnippet: snippet
		)
		let twice = IndentCorrectionUtility.reIndentUsingSearchBlock(
			oldBlock: oldBlock, searchBlock: searchBlock, newSnippet: once
		)

		XCTAssertNotEqual(once, snippet, "The first pass should re-indent the snippet.")
		XCTAssertEqual(twice, once, "A second pass must change nothing.")
	}

	/// A tab file whose search block is flattened to column 0: the first line's
	/// two-stage top-line shift used to be applied again on the second call.
	func testSecondPassChangesNothing_tabFileTopLine() {
		let oldBlock = [
			"<t2>a0", "<t1>a1", "<t1>a2", "<t0>a3", "<t0>a4", "<t0>a5", "<t1>a6", "<t0>a7",
			"<t0>a8", "<t0>a9", "<t0>a10", "<t0>a11", "<t1>a12"
		]
		let searchBlock = [
			"<t0> b0", "<t0> b1", "<t0>\t b2", "<t0> b3", "<t0>\tb4", "<t0> b5", "<t0>\t b6", "<t0> b7",
			"<t0> b8", "<t0>\t b9", "<t0> b10", "<t0>\t b11", "<t0> b12"
		]
		let snippet = [
			"<t0>c0", "<t0>   c1", "<t0>  c2", "<s0>  c3", "<t0>\t   c4", "<t0>  c5", "<t0> c6", "<s0>c7",
			"<t0>  c8", "<s0> c9", "<t0>   c10", "<t0>  c11", "<s0>  c12"
		]

		let once = IndentCorrectionUtility.reIndentUsingSearchBlock(
			oldBlock: oldBlock, searchBlock: searchBlock, newSnippet: snippet
		)
		let twice = IndentCorrectionUtility.reIndentUsingSearchBlock(
			oldBlock: oldBlock, searchBlock: searchBlock, newSnippet: once
		)

		XCTAssertEqual(twice, once, "A second pass must change nothing.")
	}
}
