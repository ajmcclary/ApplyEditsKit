import XCTest
import ApplyEditsCSupport
@testable import ApplyEditsKit

/// `String.condensingWhitespace()` (the C scan writing into the String's storage),
/// the C-string entry point `repo_condense_whitespace`, and a plain Swift reference
/// of the documented rule must produce byte-identical UTF-8.
///
/// The rule: every run of space, \t, \n, \v, \f, \r (the C locale's isspace) and
/// U+00A0 becomes one U+0020. Nothing else is whitespace: not U+0085, U+2003 or
/// U+2028, and not a 0xC2 lead byte that starts some other character.
final class CondensingWhitespaceParityTests: XCTestCase {

	/// Swift reference of the rule, independent of the C code.
	private func reference(_ string: String) -> [UInt8] {
		var out: [UInt8] = []
		var inRun = false
		for scalar in string.unicodeScalars {
			let isWhitespace: Bool
			switch scalar.value {
			case 0x20, 0x09...0x0D, 0xA0: isWhitespace = true
			default: isWhitespace = false
			}
			if isWhitespace {
				if !inRun { out.append(0x20) }
				inRun = true
			} else {
				out.append(contentsOf: String(scalar).utf8)
				inRun = false
			}
		}
		return out
	}

	private func viaCString(_ string: String) -> [UInt8]? {
		string.withCString { pointer in
			guard let raw = repo_condense_whitespace(pointer) else { return nil }
			defer { free(raw) }
			return Array(String(cString: raw).utf8)
		}
	}

	private func assertParity(_ input: String, file: StaticString = #filePath, line: UInt = #line) {
		let expected = reference(input)
		XCTAssertEqual(Array(input.condensingWhitespace().utf8), expected,
		               "condensingWhitespace() for \(input.debugDescription)", file: file, line: line)
		if !input.utf8.contains(0) {
			XCTAssertEqual(viaCString(input), expected,
			               "repo_condense_whitespace for \(input.debugDescription)", file: file, line: line)
		}
	}

	func testFixedCases() {
		let cases = [
			"", " ", "a", "hello    world", "\t\n\r\u{0B}\u{0C} x \t", "  leading and trailing  ",
			"a\u{00A0}\u{00A0}b", "a \u{00A0}\tb", "\u{00A0}", "x\u{00A0}",
			"a\u{0085}b", "a\u{2003}\u{2003}b", "a\u{2028}b", "a\u{3000}b",
			"\u{0080}\u{0081}\u{00BF}", "\u{00C2}\u{00A0}", "é à ü ñ", "日本語  テキスト", "👍🏽  🇨🇦\t👨‍👩‍👧",
			"line\r\n\r\nline", String(repeating: "word   ", count: 300),
		]
		for input in cases { assertParity(input) }
	}

	/// Embedded NUL is content for the length-based path (the C-string path stops at it).
	func testEmbeddedNULIsKept() {
		XCTAssertEqual("a\u{0}  b".condensingWhitespace(), "a\u{0} b")
		assertParity("x\u{0}\u{0}  \u{00A0}y")
	}

	func testRandomizedCorpus() {
		let alphabet: [String] = [
			"a", "Z", "0", "_", "{", " ", "  ", "\t", "\n", "\r\n", "\u{0B}", "\u{0C}", "\u{00A0}",
			"\u{0085}", "\u{0080}", "\u{00C2}", "\u{00E0}", "\u{2003}", "\u{2028}", "é", "語", "😀", "\u{0001}", "\u{007F}",
		]
		var state: UInt64 = 0x5EED_C0DE_2026_1208
		func next(_ upper: Int) -> Int {
			state = 6364136223846793005 &* state &+ 1442695040888963407
			return Int((state >> 33) % UInt64(upper))
		}
		var checked = 0
		for _ in 0..<2000 {
			let length = next(40)
			var input = ""
			for _ in 0..<length { input += alphabet[next(alphabet.count)] }
			assertParity(input)
			checked += 1
		}
		XCTAssertEqual(checked, 2000)
	}
}
