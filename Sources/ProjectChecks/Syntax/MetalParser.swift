// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

/// `MetalParser` finds the declarations in a file with Metal code.
///
/// ## Purpose
///
/// Code for the graphics processor follows the same rules as all other code. This parser reads the
/// small part of Metal's language that the project uses: structures, enumerations, constants and
/// functions. Everything else is reported, for example macros and templates.
struct MetalParser: CodeParser {
  /// `modifiers` holds the words in front of a declaration that do not belong to its type.
  ///
  /// `Set<String>`. In parameters, the same words are a part of the type.
  private static let modifiers: Set<String> = [
    "const", "constant", "constexpr", "fragment", "inline", "kernel", "static", "vertex",
  ]

  /// `targetWords` holds the modifiers that say something about what a pointer points at.
  ///
  /// `Set<String>`. They belong to the type of a pointer or a reference.
  private static let targetWords: Set<String> = ["const", "constant"]

  /// `otherWords` holds the words that start declarations which the project does not use.
  ///
  /// `Set<String>`. They would otherwise be taken for the name of a type.
  private static let otherWords: Set<String> = [
    "class", "extern", "namespace", "template", "typedef", "union", "using",
  ]

  /// `reader` is the way through the code.
  ///
  /// `CodeReader`. Also keeps what was found.
  var reader: CodeReader

  /// `readDeclarations()` reads everything up to the end of a structure or the file.
  ///
  /// - Returns: `[Declaration]`. In the order they are written.
  mutating func readDeclarations() -> [Declaration] {
    var found: [Declaration] = []
    while let token = reader.current, !reader.isNext("}") {
      if token.kind == .directive {
        readDirective()
      } else if reader.isNext(";") || skipNamespace() {
        reader.place += 1
      } else {
        found += readDeclaration()
      }
    }
    return found
  }

  /// `readDirective()` reads the name of an included file.
  ///
  /// Instructions to the compiler are left to ``ConstructRule``. Macros and conditions are unknown
  /// code, because they can hide other code from the checks.
  private mutating func readDirective() {
    guard let directive = reader.current, ["#include", "#pragma"].contains(directive.text) else {
      reader.skipUnknownCode(from: reader.place)
      return
    }
    reader.place += 1
    let start = reader.current
    var name = ""
    while let token = reader.current, !token.isFirstOnLine {
      name += token.text
      reader.place += 1
    }
    if let start, directive.text == "#include" {
      let module = name.filter { !"<>\"".contains($0) }
      reader.imports.append(SourceCode.Import(module: module, position: start.position))
    }
  }

  /// `skipNamespace()` moves to the end of the line that makes Metal's own names available.
  ///
  /// - Returns: `Bool`. `false` if something else comes next.
  private mutating func skipNamespace() -> Bool {
    let words = reader.code[reader.place...].prefix(4).map(\.text)
    guard words == ["using", "namespace", "metal", ";"] else { return false }
    reader.place += 3
    return true
  }

  /// `readDeclaration()` reads one declaration with its documentation, or several of one type.
  ///
  /// - Returns: `[Declaration]`. Documentation belongs to the first one. Empty for unknown code.
  private mutating func readDeclaration() -> [Declaration] {
    let start = reader.place
    var modifiers: [String] = []
    var attributes = takeAttributes()
    while let token = reader.current, token.kind == .word, Self.modifiers.contains(token.text) {
      modifiers.append(token.text)
      reader.place += 1
      attributes += takeAttributes()
    }
    guard var found = readDeclaration(with: modifiers) else {
      reader.skipUnknownCode(from: start)
      return []
    }
    for index in found.indices {
      found[index].attributes = attributes
      found[index].modifiers = modifiers
      found[index].extent = start..<min(reader.place, reader.code.count)
    }
    found[0].documentation = reader.takeDocumentation(before: start)
    return found
  }

  /// `takeAttributes()` reads all attributes that come next, such as `[[fragment]]`.
  ///
  /// - Returns: `[String]`. The words between the brackets.
  private mutating func takeAttributes() -> [String] {
    let start = reader.place
    while startsAttribute(at: reader.place) {
      reader.skipGroup()
    }
    return reader.code[start..<reader.place].filter { $0.kind == .word }.map(\.text)
  }

  /// `startsAttribute(at:)` tells if an attribute starts at a place.
  ///
  /// - Parameter place: `Int`. A place in the code, or a place after its end.
  /// - Returns: `Bool`. `true` for two square brackets.
  private func startsAttribute(at place: Int) -> Bool {
    reader.isSymbol(["["], at: place) && reader.isSymbol(["["], at: place + 1)
  }

  /// `readDeclaration(with:)` reads the rest of a declaration.
  ///
  /// - Parameter modifiers: `[String]`. The words in front of it.
  /// - Returns: `[Declaration]?`. At least one, or `nil` for unknown code.
  private mutating func readDeclaration(with modifiers: [String]) -> [Declaration]? {
    switch reader.current?.text {
    case "struct": readStructure().map { [$0] }
    case "enum": readEnumeration().map { [$0] }
    case let word? where Self.otherWords.contains(word): nil
    default: readFunctionOrValues(with: modifiers)
    }
  }

  /// `readStructure()` reads a structure and its members.
  ///
  /// - Returns: `Declaration?`. `nil` if it has no name or no members.
  private mutating func readStructure() -> Declaration? {
    reader.place += 1
    guard reader.isName(at: reader.place), let name = reader.takeName(), reader.isNext("{") else {
      return nil
    }
    var structure = Declaration(kind: .structure, name: name.text, position: name.position)
    reader.place += 1
    structure.members = readDeclarations()
    reader.place += 1
    return structure
  }

  /// `readEnumeration()` reads an enumeration and its cases.
  ///
  /// - Returns: `Declaration?`. `nil` if it has no name or no cases.
  private mutating func readEnumeration() -> Declaration? {
    reader.place += reader.code[reader.place...].dropFirst().first?.text == "class" ? 2 : 1
    guard reader.isName(at: reader.place), let name = reader.takeName() else { return nil }
    var enumeration = Declaration(kind: .enumeration, name: name.text, position: name.position)
    if reader.isNext(":") {
      reader.place += 1
      enumeration.inheritedTypes = [readText { $0.isNext("{") || $0.isNext(";") }]
    }
    guard reader.isNext("{") else { return nil }
    reader.place += 1
    while reader.isName(at: reader.place) {
      let start = reader.place
      guard let name = reader.takeName() else { return nil }
      var item = Declaration(kind: .enumerationCase, name: name.text, position: name.position)
      _ = readText { $0.isNext(",") || $0.isNext("}") }
      item.extent = start..<reader.place
      item.documentation = reader.takeDocumentation(before: start)
      enumeration.members.append(item)
      reader.place += reader.isNext(",") ? 1 : 0
    }
    guard reader.isNext("}") else { return nil }
    reader.place += 1
    return enumeration
  }

  /// `readFunctionOrValues(with:)` reads a function, or one or more values of one type.
  ///
  /// - Parameter modifiers: `[String]`. The words in front of it. A constant can have settings in
  ///   parentheses, which look like a function without a body.
  /// - Returns: `[Declaration]?`. `nil` for unknown code, and for a function without a body.
  private mutating func readFunctionOrValues(with modifiers: [String]) -> [Declaration]? {
    guard let (target, name) = readTypeAndName() else { return nil }
    let isPointer = target.hasSuffix("*") || target.hasSuffix("&")
    let words = isPointer ? modifiers.filter(Self.targetWords.contains) : []
    let type = (words + [target]).joined(separator: " ")
    if reader.isNext("(") {
      if let function = readFunction(name, returning: type) {
        return [function]
      }
      guard modifiers.contains(where: { $0.hasPrefix("const") }) else { return nil }
    }
    var values: [Declaration] = []
    var next: CodeReader.Name? = name
    while let name = next {
      var value = Declaration(kind: .property, name: name.text, position: name.position)
      value.type = type + readLength()
      values.append(value)
      _ = readText { $0.isNext(",") || $0.isNext(";") || $0.isNext("}") }
      guard reader.isNext(",") else { break }
      reader.place += 1
      next = reader.isName(at: reader.place) ? reader.takeName() : nil
    }
    return reader.isNext(";") ? values : nil
  }

  /// `readFunction(_:returning:)` reads the parameters of a function, and skips its body.
  ///
  /// - Parameters:
  ///   - name: `CodeReader.Name`. The name in front of the parameters.
  ///   - type: `String`. The type in front of the name.
  /// - Returns: `Declaration?`. `nil` if there is no body. The next piece of code is then still the
  ///   opening parenthesis, because it can also hold the settings of a value.
  private mutating func readFunction(
    _ name: CodeReader.Name, returning type: String
  ) -> Declaration? {
    var function = Declaration(kind: .function, name: name.text, position: name.position)
    function.type = type == "void" ? nil : type
    let before = reader
    reader.place += 1
    while !reader.isNext(")") {
      guard let (type, name) = readTypeAndName() else {
        reader = before
        return nil
      }
      function.parameters.append(
        Declaration.Parameter(label: "_", name: name.text, type: type + readLength()))
      _ = readText { $0.isNext(",") || $0.isNext(")") }
      reader.place += reader.isNext(",") ? 1 : 0
    }
    reader.place += 1
    if reader.current?.text == "const" {
      reader.place += 1
    }
    guard reader.isNext("{") else {
      reader = before
      return nil
    }
    reader.skipGroup()
    return function
  }

  /// `readTypeAndName()` reads a type and the name behind it.
  ///
  /// - Returns: `(type: String, name: CodeReader.Name)?`. The type with single spaces. `nil` if one
  ///   of them is missing.
  private mutating func readTypeAndName() -> (type: String, name: CodeReader.Name)? {
    let type = readText { reader in
      reader.isName(at: reader.place)
        && reader.isSymbol(["(", ")", "[", "=", ",", ";", ":", "{"], at: reader.place + 1)
    }
    guard !type.isEmpty, reader.isName(at: reader.place), let name = reader.takeName() else {
      return nil
    }
    return (type, name)
  }

  /// `readLength()` reads the number of values in a list, such as `[4]`.
  ///
  /// - Returns: `String`. With its brackets. Empty if there is only one value.
  private mutating func readLength() -> String {
    guard reader.isNext("["), !startsAttribute(at: reader.place) else { return "" }
    reader.place += 1
    let length = readText { $0.isNext("]") }
    reader.place += 1
    return "[\(length)]"
  }

  /// `readText(until:)` reads code until a condition holds.
  ///
  /// - Parameter isAtEnd: `(CodeReader) -> Bool`. Judges the next place. It is not asked inside of
  ///   brackets.
  /// - Returns: `String`. The code with single spaces. Ends also at the end of a statement or a
  ///   structure.
  private mutating func readText(until isAtEnd: (CodeReader) -> Bool) -> String {
    var text = ""
    var depth = 0
    while let token = reader.current {
      if depth == 0, isAtEnd(reader) || reader.isSymbol([";", "}", ")"], at: reader.place) {
        break
      }
      depth += reader.bracketChange(at: reader.place) + reader.angleChange(at: reader.place)
      text += (text.isEmpty || token.followsDirectly ? "" : " ") + token.text
      reader.place += 1
    }
    return text
  }
}
