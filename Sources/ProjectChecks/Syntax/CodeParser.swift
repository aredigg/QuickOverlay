// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

/// `CodeParser` finds the declarations in the files of one programming language.
///
/// ## Purpose
///
/// Lets every rule check Swift and Metal in the same way. Code that a parser does not understand is
/// reported, so that nothing escapes the checks in silence.
protocol CodeParser: SendableMetatype {
  /// `reader` is the way through the code.
  ///
  /// `CodeReader`. Also keeps what was found.
  var reader: CodeReader { get set }

  /// `init(reader:)` prepares to read a file from its start.
  ///
  /// - Parameter reader: `CodeReader`. The code of the file.
  init(reader: CodeReader)

  /// `readDeclarations()` reads everything up to the end of a type or the file.
  ///
  /// - Returns: `[Declaration]`. In the order they are written.
  mutating func readDeclarations() -> [Declaration]
}

extension CodeParser {
  /// `file(from:)` takes the text of a file apart.
  ///
  /// - Parameter text: `String`. The whole content of the file.
  /// - Returns: `SourceCode`. The parts of the file. A closing brace without an opening one is
  ///   reported as unknown code.
  static func file(from text: String) -> SourceCode {
    var parser = Self(reader: CodeReader(tokens: CodeLexer.tokens(in: text)))
    var declarations = parser.readDeclarations()
    while parser.reader.current != nil {
      parser.reader.skipUnknownCode(from: parser.reader.place)
      declarations += parser.readDeclarations()
    }
    return parser.reader.file(with: declarations)
  }
}
