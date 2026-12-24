// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

/// `ErrorRule` finds errors that nobody can explain to the user.
///
/// ## Purpose
///
/// A user who only reads that something failed cannot do anything about it. Each error must have a
/// message, and each function for other modules must tell which errors it has, so that none is
/// overlooked.
struct ErrorRule: ProjectRule {
  /// `findings(in:)` looks at the app and its modules.
  ///
  /// - Parameter project: `Project`. Everything that is checked.
  /// - Returns: `[Finding]`. In the order of the files. Tests and this tool have no users to tell.
  func findings(in project: Project) -> [Finding] {
    project.files.flatMap { file -> [Finding] in
      guard !file.isTest, file.module != "ProjectChecks" else { return [] }
      return findings(among: file.source?.declarations ?? [], inPublicProtocol: false, in: file)
    }
  }

  /// `findings(among:inPublicProtocol:in:)` judges declarations and their members.
  ///
  /// - Parameters:
  ///   - declarations: `[Declaration]`. What to judge.
  ///   - inPublicProtocol: `Bool`. `true` for what a public protocol asks for, which is as public
  ///     as the protocol.
  ///   - file: `ProjectFile`. Where they stand.
  /// - Returns: `[Finding]`. In the order of the declarations.
  private func findings(
    among declarations: [Declaration], inPublicProtocol: Bool, in file: ProjectFile
  ) -> [Finding] {
    declarations.flatMap { declaration -> [Finding] in
      let isPublic =
        inPublicProtocol
        || !declaration.modifiers.filter(["open", "package", "public"].contains).isEmpty
      var messages: [String] = []
      if declaration.name != "ExplainedError", declaration.inheritedTypes.contains(where: isSilent)
      {
        messages.append("Follow `ExplainedError`, so that the user learns what happened.")
      }
      if isPublic, declaration.thrownType == "any Error" {
        messages.append("Name the type of the errors, such as `throws(FileError)`.")
      }
      return messages.map {
        Finding(path: file.path, position: declaration.position, message: $0)
      }
        + findings(
          among: declaration.members,
          inPublicProtocol: isPublic && declaration.kind == .protocol, in: file)
    }
  }

  /// `isSilent(_:)` tells if a protocol makes an error without a message.
  ///
  /// - Parameter type: `String`. A protocol, perhaps with its module, such as `Swift::Error`.
  /// - Returns: `Bool`. `true` for the two protocols of Apple.
  private func isSilent(_ type: String) -> Bool {
    let name = type.split { ":.".contains($0) }.last
    return name == "Error" || name == "LocalizedError"
  }
}
