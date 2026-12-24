// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

/// `CodeLexer` splits the text of a file with Swift or Metal code into tokens.
///
/// ## Purpose
///
/// Finds the border between code, texts and comments, which every rule about code depends on. Code
/// that is inserted into a string counts as code. Metal needs no lexer of its own, because all of
/// its texts, numbers, words and comments can also be read as Swift.
struct CodeLexer {
  /// `Mark` remembers where a token starts.
  ///
  /// ## Purpose
  ///
  /// Keeps the start of a token while the lexer moves on to find its end.
  private struct Mark {
    /// `index` is the start in the source.
    ///
    /// `Int`. Counted from 0.
    let index: Int

    /// `position` is the same place as line and column.
    ///
    /// `SourcePosition`. Used in the finished token.
    let position: SourcePosition
  }

  /// `wordsBeforePattern` holds the keywords that a regular expression can follow.
  ///
  /// `Set<String>`. After any other word, a slash means division.
  private static let wordsBeforePattern: Set<String> = [
    "as", "await", "case", "guard", "if", "in", "is", "return", "throw", "try", "where", "while",
  ]

  /// `source` is the text of the file.
  ///
  /// `[Unicode.Scalar]`. Allows fast access to any place.
  private let source: [Unicode.Scalar]

  /// `index` is the place that is read next.
  ///
  /// `Int`. Counted from 0.
  private var index = 0

  /// `line` is the number of the line that is read.
  ///
  /// `Int`. Counted from 1.
  private var line = 1

  /// `lineStart` is where that line starts in the source.
  ///
  /// `Int`. Counted from 0.
  private var lineStart = 0

  /// `previousEnd` is where the last finished token ended.
  ///
  /// `Int`. The place just after it, or -1 before the first token.
  private var previousEnd = -1

  /// `previousLine` is the line where the last finished token ended.
  ///
  /// `Int`. 0 before the first token.
  private var previousLine = 0

  /// `tokens` holds the tokens found so far.
  ///
  /// `[Token]`. In the order they are written.
  private var tokens: [Token] = []

  /// `tokens(in:)` splits a text into its pieces.
  ///
  /// - Parameter text: `String`. The whole content of the file.
  /// - Returns: `[Token]`. All pieces in the order they are written.
  static func tokens(in text: String) -> [Token] {
    var lexer = CodeLexer(text: text)
    lexer.readCode(insideText: false)
    return lexer.tokens
  }

  /// `init(text:)` prepares to read a file from its start.
  ///
  /// - Parameter text: `String`. The whole content of the file.
  private init(text: String) {
    source = Array(text.unicodeScalars)
  }

  /// `current` is the character that is read next.
  ///
  /// `Unicode.Scalar?`. `nil` at the end of the file.
  private var current: Unicode.Scalar? {
    character(after: 0)
  }

  /// `mark` is the place that is read next.
  ///
  /// `Mark`. Taken before a token is read.
  private var mark: Mark {
    Mark(index: index, position: SourcePosition(line: line, column: index - lineStart + 1))
  }

  /// `followsValue` tells if the last token can stand on the left side of a division.
  ///
  /// `Bool`. `false` where a regular expression can start.
  private var followsValue: Bool {
    guard let last = tokens.last else { return false }
    return switch last.kind {
    case .number, .text, .escapedWord: true
    case .word: !Self.wordsBeforePattern.contains(last.text)
    case .symbol: [")", "]", "}"].contains(last.text)
    case .directive, .attribute, .documentation, .comment: false
    }
  }

  /// `startsWord(_:)` tells if a word can start with a character.
  ///
  /// - Parameter character: `Unicode.Scalar`. The character to judge.
  /// - Returns: `Bool`. `true` for letters, the underscore, the dollar sign and all characters
  ///   outside ASCII.
  private static func startsWord(_ character: Unicode.Scalar) -> Bool {
    switch character {
    case "a"..."z", "A"..."Z", "_", "$": true
    default: !character.isASCII
    }
  }

  /// `continuesWord(_:)` tells if a character can stand inside a word.
  ///
  /// - Parameter character: `Unicode.Scalar`. The character to judge.
  /// - Returns: `Bool`. `true` for everything that can start a word, and for digits.
  private static func continuesWord(_ character: Unicode.Scalar) -> Bool {
    startsWord(character) || ("0"..."9").contains(character)
  }

  /// `isOperator(_:)` tells if a character can be part of an operator.
  ///
  /// - Parameter character: `Unicode.Scalar`. The character to judge.
  /// - Returns: `Bool`. `false` for a dot, which has rules of its own.
  private static func isOperator(_ character: Unicode.Scalar) -> Bool {
    "/=-+!*%<>&|^~?".unicodeScalars.contains(character)
  }

  /// `character(after:)` looks ahead without moving.
  ///
  /// - Parameter distance: `Int`. How many characters to look ahead, 0 or more.
  /// - Returns: `Unicode.Scalar?`. The character there, or `nil` after the end of the file.
  private func character(after distance: Int) -> Unicode.Scalar? {
    index + distance < source.count ? source[index + distance] : nil
  }

  /// `continues(with:)` tells if a certain text comes next.
  ///
  /// - Parameter expected: `String`. The text to look for.
  /// - Returns: `Bool`. `true` if the file has exactly this text here.
  private func continues(with expected: String) -> Bool {
    source[index...].starts(with: expected.unicodeScalars)
  }

  /// `advance(by:)` moves on and keeps count of the lines.
  ///
  /// - Parameter count: `Int`. How many characters to move. Stops at the end of the file.
  private mutating func advance(by count: Int = 1) {
    for _ in 0..<count where index < source.count {
      if source[index] == "\n" {
        line += 1
        lineStart = index + 1
      }
      index += 1
    }
  }

  /// `advance(while:)` moves on as long as a condition holds.
  ///
  /// - Parameter condition: `(Unicode.Scalar) -> Bool`. Judges the next character.
  private mutating func advance(while condition: (Unicode.Scalar) -> Bool) {
    while let next = current, condition(next) {
      advance()
    }
  }

  /// `finish(_:from:)` adds the token that ends here, unless it is empty.
  ///
  /// - Parameters:
  ///   - kind: `Token.Kind`. What sort of token it is.
  ///   - start: `Mark`. Where it started.
  private mutating func finish(_ kind: Token.Kind, from start: Mark) {
    guard start.index < index else { return }
    var characters = source[start.index..<index]
    if kind == .escapedWord {
      characters = characters.filter { $0 != "`" }[...]
    }
    tokens.append(
      Token(
        kind: kind,
        text: String(String.UnicodeScalarView(characters)),
        position: start.position,
        isFirstOnLine: previousLine < start.position.line,
        followsDirectly: previousEnd == start.index
      ))
    previousEnd = index
    previousLine = line
  }

  /// `readCode(insideText:)` reads tokens until the code ends.
  ///
  /// - Parameter insideText: `Bool`. `true` for code that is inserted into a string. It ends at
  ///   its closing parenthesis. Other code ends at the end of the file.
  private mutating func readCode(insideText: Bool) {
    var depth = 0
    while true {
      advance { [" ", "\t", "\r", "\n", "\u{FEFF}"].contains($0) }
      guard let next = current else { return }
      if next == "(" {
        depth += 1
      } else if next == ")" {
        depth -= 1
      }
      readToken(startingWith: next)
      if insideText && depth < 0 {
        return
      }
    }
  }

  /// `readToken(startingWith:)` reads one token of any kind.
  ///
  /// - Parameter first: `Unicode.Scalar`. The character that is read next.
  private mutating func readToken(startingWith first: Unicode.Scalar) {
    let start = mark
    switch first {
    case "\"":
      readText(from: start)
    case "#":
      readAfterNumberSign(from: start)
    case "/":
      readAfterSlash(from: start)
    case "`":
      advance()
      advance { $0 != "`" && $0 != "\n" }
      advance()
      finish(.escapedWord, from: start)
    case "0"..."9":
      readNumber(from: start)
    case "@":
      advance()
      advance(while: Self.continuesWord)
      while let path = attributePath {
        advance(by: path)
        advance(while: Self.continuesWord)
      }
      finish(.attribute, from: start)
    case _ where Self.startsWord(first):
      advance(while: Self.continuesWord)
      finish(.word, from: start)
    case _ where Self.isOperator(first) || continues(with: ".."):
      readOperator(from: start)
    default:
      advance(by: continues(with: "::") ? 2 : 1)
      finish(.symbol, from: start)
    }
  }

  /// `attributePath` is the length of the mark between a module and an attribute's name.
  ///
  /// `Int?`. 1 for a dot, 2 for two colons, and `nil` if the attribute is finished.
  private var attributePath: Int? {
    let length = continues(with: "::") ? 2 : 1
    guard length == 2 || current == ".", let next = character(after: length) else { return nil }
    return Self.startsWord(next) ? length : nil
  }

  /// `readText(from:)` reads a string, and the code that is inserted into it.
  ///
  /// - Parameter start: `Mark`. Where the string starts.
  private mutating func readText(from start: Mark) {
    var start = start
    var hashes = 0
    while character(after: hashes) == "#" {
      hashes += 1
    }
    advance(by: hashes)
    let quotes = opensSeveralLines ? "\"\"\"" : "\""
    advance(by: quotes.count)
    let end = quotes + String(repeating: "#", count: hashes)
    let escape = "\\" + String(repeating: "#", count: hashes)
    while let next = current {
      if continues(with: end) {
        advance(by: end.count)
        break
      } else if continues(with: escape + "(") {
        finish(.text, from: start)
        let insertion = mark
        advance(by: escape.count + 1)
        finish(.symbol, from: insertion)
        readCode(insideText: true)
        start = mark
      } else if continues(with: escape) {
        advance(by: escape.count + 1)
      } else if next == "\n" && quotes.count == 1 {
        break
      } else {
        advance()
      }
    }
    finish(.text, from: start)
  }

  /// `opensSeveralLines` tells if a string over several lines starts here.
  ///
  /// `Bool`. `true` if three quotation marks come next and nothing else stands on the line.
  private var opensSeveralLines: Bool {
    guard continues(with: "\"\"\"") else { return false }
    return source[(index + 3)...].first { $0 != " " && $0 != "\t" && $0 != "\r" } == "\n"
  }

  /// `readAfterNumberSign(from:)` reads a raw string, a regular expression or a directive.
  ///
  /// - Parameter start: `Mark`. Where the number sign stands.
  private mutating func readAfterNumberSign(from start: Mark) {
    var hashes = 1
    while character(after: hashes) == "#" {
      hashes += 1
    }
    switch character(after: hashes) {
    case "\"":
      readText(from: start)
    case "/":
      let end = "/" + String(repeating: "#", count: hashes)
      advance(by: hashes + 1)
      while current != nil && !continues(with: end) {
        advance()
      }
      advance(by: end.count)
      finish(.text, from: start)
    default:
      advance()
      advance(while: Self.continuesWord)
      finish(.directive, from: start)
    }
  }

  /// `readAfterSlash(from:)` reads a comment, a regular expression or an operator.
  ///
  /// - Parameter start: `Mark`. Where the slash stands.
  private mutating func readAfterSlash(from start: Mark) {
    if continues(with: "//") {
      let isDocumentation = continues(with: "///") && character(after: 3) != "/"
      advance { $0 != "\n" }
      finish(isDocumentation ? .documentation : .comment, from: start)
    } else if continues(with: "/*") {
      readBlockComment(from: start)
    } else if let length = patternLength {
      advance(by: length)
      finish(.text, from: start)
    } else {
      readOperator(from: start)
    }
  }

  /// `readBlockComment(from:)` reads a comment that can contain other comments.
  ///
  /// - Parameter start: `Mark`. Where the comment starts.
  private mutating func readBlockComment(from start: Mark) {
    var depth = 0
    repeat {
      if continues(with: "/*") {
        depth += 1
        advance(by: 2)
      } else if continues(with: "*/") {
        depth -= 1
        advance(by: 2)
      } else {
        advance()
      }
    } while depth > 0 && current != nil
    finish(.comment, from: start)
  }

  /// `patternLength` is the length of the regular expression that starts here.
  ///
  /// `Int?`. Number of characters with both slashes, or `nil` if the slash means division.
  private var patternLength: Int? {
    guard !followsValue, let first = character(after: 1), first != " ", first != "\t" else {
      return nil
    }
    var length = 1
    var isInsideBrackets = false
    while let next = character(after: length), next != "\n" {
      switch next {
      case "\\": length += 1
      case "[": isInsideBrackets = true
      case "]": isInsideBrackets = false
      case "/" where !isInsideBrackets: return length + 1
      default: break
      }
      length += 1
    }
    return nil
  }

  /// `readNumber(from:)` reads a number in any notation.
  ///
  /// - Parameter start: `Mark`. Where the number starts.
  private mutating func readNumber(from start: Mark) {
    let exponents: [Unicode.Scalar] = continues(with: "0x") ? ["p", "P"] : ["e", "E"]
    while let next = current {
      if Self.continuesWord(next) {
        advance()
        if exponents.contains(next) && (current == "-" || current == "+") {
          advance()
        }
      } else if next == ".", let digit = character(after: 1), ("0"..."9").contains(digit) {
        advance(by: 2)
      } else {
        break
      }
    }
    finish(.number, from: start)
  }

  /// `readOperator(from:)` reads an operator of one or more characters.
  ///
  /// - Parameter start: `Mark`. Where the operator starts.
  private mutating func readOperator(from start: Mark) {
    let allowsDots = current == "."
    repeat {
      advance()
    } while !continues(with: "//") && !continues(with: "/*")
      && current.map { Self.isOperator($0) || (allowsDots && $0 == ".") } ?? false
    finish(.symbol, from: start)
  }
}
