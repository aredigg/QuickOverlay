// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

@testable import ProjectChecks

extension SourceCode {
  /// `outline` lists all declarations in a form that is easy to compare.
  ///
  /// `String`. One line for each declaration, moved in for each level.
  var outline: String {
    Self.lines(for: declarations, indent: "").joined(separator: "\n")
  }

  /// `lines(for:indent:)` describes declarations and their members.
  ///
  /// - Parameters:
  ///   - declarations: `[Declaration]`. What to describe.
  ///   - indent: `String`. What to put in front of each line.
  /// - Returns: `[String]`. One line for each declaration.
  private static func lines(for declarations: [Declaration], indent: String) -> [String] {
    declarations.flatMap { declaration in
      var line = "\(indent)\(declaration.kind) \(declaration.fullName)"
      for parameter in declaration.parameters {
        line += " | \(parameter.name ?? "-"): \(parameter.type)"
      }
      if let thrown = declaration.thrownType { line += " throws \(thrown)" }
      if let type = declaration.type { line += " -> \(type)" }
      if !declaration.inheritedTypes.isEmpty {
        line += " : " + declaration.inheritedTypes.joined(separator: ", ")
      }
      return [line] + lines(for: declaration.members, indent: indent + "  ")
    }
  }
}
