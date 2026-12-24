// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

/// `DocumentationRule` requires complete documentation of every declaration.
///
/// ## Purpose
///
/// Makes it easy to judge what each piece of code does, and if it is still needed. Apple's
/// formatter checks public declarations only, and not whether types are stated.
struct DocumentationRule: ProjectRule {
  /// `findings(in:)` compares the documentation with the code.
  ///
  /// - Parameter project: `Project`. Everything that is checked.
  /// - Returns: `[Finding]`. One for each part that is missing or wrong. Code that the parser does
  ///   not understand also gives a finding, because its documentation cannot be checked.
  func findings(in project: Project) -> [Finding] {
    project.files.flatMap { file -> [Finding] in
      guard let source = file.source else { return [] }
      return source.unknownCode.map { position in
        Finding(
          path: file.path,
          position: position,
          message: "This code is not understood. Write it differently, or extend its parser."
        )
      } + source.declarations.flatMap { findings(for: $0, in: file.path) }
    }
  }

  /// `findings(for:in:)` checks a declaration and everything inside it.
  ///
  /// - Parameters:
  ///   - declaration: `Declaration`. What to check. Extensions need no documentation of their own.
  ///   - path: `String`. The file it stands in.
  /// - Returns: `[Finding]`. From top to bottom.
  private func findings(for declaration: Declaration, in path: String) -> [Finding] {
    let messages = declaration.kind == .extension ? [] : messages(for: declaration)
    return messages.map { Finding(path: path, position: declaration.position, message: $0) }
      + declaration.members.flatMap { findings(for: $0, in: path) }
  }

  /// `messages(for:)` checks one declaration without its members.
  ///
  /// - Parameter declaration: `Declaration`. What to check.
  /// - Returns: `[String]`. One message for each fault.
  private func messages(for declaration: Declaration) -> [String] {
    let name = declaration.fullName
    guard !declaration.documentation.isEmpty else {
      return ["`\(name)` has no documentation directly above it."]
    }
    let comment = DocumentationComment(lines: declaration.documentation)
    var messages: [String] = []
    if !comment.summary.hasPrefix("`\(name)` ") {
      messages.append("The documentation must start with `\(name)` and say what it is or does.")
    }
    if declaration.documentation.contains(where: { $0.contains(/\b(FIXME|TODO)\b/) }) {
      messages.append("Notes about later work belong in Todo.md.")
    }
    switch declaration.kind {
    case .actor, .class, .enumeration, .protocol, .structure:
      if !comment.hasPurpose && !declaration.attributes.contains("Suite") {
        messages.append("`\(name)` needs a section \"## Purpose\" that says why it exists.")
      }
    case .property:
      messages += typeMessages(comment.statedType, expected: declaration.type, for: name)
    default:
      messages += parameterMessages(for: declaration, comment: comment)
      messages += resultMessages(for: declaration, comment: comment)
    }
    return messages
  }

  /// `typeMessages(_:expected:for:)` compares a type in the documentation with the code.
  ///
  /// - Parameters:
  ///   - stated: `String?`. The type in the documentation, without spaces.
  ///   - expected: `String?`. The type in the code, or `nil` if the code does not state it.
  ///   - name: `String`. What the type belongs to.
  /// - Returns: `[String]`. One message if the types differ or if none is documented.
  private func typeMessages(
    _ stated: String?, expected: String?, for name: String
  ) -> [String] {
    guard let expected else {
      return stated == nil ? ["`\(name)` must state its type, such as \"`Double`.\""] : []
    }
    return stated == expected.filter { !$0.isWhitespace }
      ? [] : ["`\(name)` must state its type as \"`\(expected)`.\""]
  }

  /// `parameterMessages(for:comment:)` checks that each parameter is explained with its type.
  ///
  /// - Parameters:
  ///   - declaration: `Declaration`. A function, an initializer, a subscript or a case.
  ///   - comment: `DocumentationComment`. Its documentation.
  /// - Returns: `[String]`. One message for each parameter with a fault.
  private func parameterMessages(
    for declaration: Declaration, comment: DocumentationComment
  ) -> [String] {
    let parameters = declaration.parameters
    if declaration.kind == .enumerationCase, parameters.count == 1, parameters[0].name == nil {
      return typeMessages(
        comment.statedType, expected: parameters[0].type, for: declaration.fullName)
    }
    return parameters.flatMap { parameter -> [String] in
      guard let name = parameter.name else {
        return ["A value without a name cannot be documented. Give it a name."]
      }
      guard let description = comment.parameters[name] else {
        return ["Parameter `\(name)` is not documented."]
      }
      return typeMessages(
        DocumentationComment.leadingType(of: description), expected: parameter.type, for: name)
    }
  }

  /// `resultMessages(for:comment:)` checks that the result and the errors are explained.
  ///
  /// - Parameters:
  ///   - declaration: `Declaration`. A function, an initializer or a subscript.
  ///   - comment: `DocumentationComment`. Its documentation.
  /// - Returns: `[String]`. Empty if nothing is returned or thrown, or if both are explained. Tests
  ///   do not have to explain errors, because every error makes them fail.
  private func resultMessages(
    for declaration: Declaration, comment: DocumentationComment
  ) -> [String] {
    var messages: [String] = []
    if let type = declaration.type, [.function, .subscript].contains(declaration.kind) {
      if let result = comment.result {
        messages += typeMessages(
          DocumentationComment.leadingType(of: result), expected: type, for: "Returns")
      } else {
        messages.append("The result is not documented. Add \"- Returns: `\(type)`.\"")
      }
    }
    if let type = declaration.thrownType, !declaration.attributes.contains("Test") {
      let isNamed = type == "any Error" || comment.failure?.contains("`\(type)`") == true
      if comment.failure == nil || !isNamed {
        messages.append("The errors are not documented. Add \"- Throws:\" with `\(type)`.")
      }
    }
    return messages
  }
}
