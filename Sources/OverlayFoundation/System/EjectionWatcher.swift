// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

#if os(macOS)
  import DiskArbitration
  import Foundation

  /// `EjectionWatcher` lets go of a disk when the user wants to eject it.
  ///
  /// ## Purpose
  ///
  /// macOS cannot eject a disk as long as an app has a file open there. Before it tries, it asks
  /// all apps, and gives them ten seconds for an answer. Apple's player closes its files a moment
  /// after it was given up. So this only answers when none is open any more.
  ///
  /// Nobody is asked if a disk is just pulled out.
  @MainActor public final class EjectionWatcher {
    /// `Listener` answers the questions of macOS.
    ///
    /// ## Purpose
    ///
    /// They arrive on a thread of their own. This one may wait, so the interface goes on.
    private final class Listener: Sendable {
      /// `limit` is how long macOS has to wait at most.
      ///
      /// `Duration`. Then macOS finds out itself that a file is still open.
      private let limit: Duration

      /// `letGo` closes the files on a disk.
      ///
      /// `(Disk) -> Void`. It cannot know about those that are just being opened.
      private let letGo: @MainActor @Sendable (Disk) -> Void

      /// `init(limit:letGo:)` creates a listener.
      ///
      /// - Parameters:
      ///   - limit: `Duration`. How long macOS has to wait at most.
      ///   - letGo: `(Disk) -> Void`. Closes the files on a disk.
      init(limit: Duration, letGo: @escaping @MainActor @Sendable (Disk) -> Void) {
        (self.limit, self.letGo) = (limit, letGo)
      }

      /// `listen(in:)` lets macOS ask this listener before it tries to eject a disk.
      ///
      /// - Parameter session: `DASession`. The connection to macOS. It must end before this does.
      func listen(in session: DASession) {
        let address = unsafe Unmanaged.passUnretained(self).toOpaque()
        unsafe DARegisterDiskUnmountApprovalCallback(
          session, nil,
          { disk, address in
            let details = DADiskCopyDescription(disk) as? [String: Any]
            let place = details?[kDADiskDescriptionVolumePathKey as String] as? URL
            if let address = unsafe address, let disk = place.flatMap(Disk.init(of:)) {
              unsafe Unmanaged<Listener>.fromOpaque(address).takeUnretainedValue().free(disk)
            }
            return nil
          }, address)
      }

      /// `free(_:)` waits until no file on a disk is open any more.
      ///
      /// - Parameter disk: `Disk`. The user wants to eject it.
      private func free(_ disk: Disk) {
        let end = ContinuousClock.now + limit
        while disk.isInUse, ContinuousClock.now < end {
          let isDone = DispatchSemaphore(value: 0)
          Task { @MainActor [letGo] in
            letGo(disk)
            isDone.signal()
          }
          guard isDone.wait(atMost: ContinuousClock.now.duration(to: end)) else { return }
          Thread.sleep(forTimeInterval: 0.005)
        }
      }
    }

    /// `session` is the connection to the part of macOS that ejects disks.
    ///
    /// `DASession`. It ends together with this.
    private let session: DASession

    /// `queue` is where the questions arrive.
    ///
    /// `DispatchQueue`. One after the other.
    private let queue = DispatchQueue(label: "ejection")

    /// `listener` answers them.
    ///
    /// `Listener`. macOS only knows its address, so this must keep it.
    private let listener: Listener

    /// `init(limit:letGo:)` begins to listen.
    ///
    /// The result is `nil` if macOS does not allow that.
    ///
    /// - Parameters:
    ///   - limit: `Duration`. How long macOS has to wait at most, if a file is still needed. Much
    ///     less than ten seconds, because macOS then thinks that the app hangs.
    ///   - letGo: `(Disk) -> Void`. Closes the files on a disk. Only called if there are any, and
    ///     again until all of them are closed.
    public init?(
      limit: Duration = .seconds(5), letGo: @escaping @MainActor @Sendable (Disk) -> Void
    ) {
      guard let session = DASessionCreate(kCFAllocatorDefault) else { return nil }
      self.session = session
      listener = Listener(limit: limit, letGo: letGo)
      listener.listen(in: session)
      DASessionSetDispatchQueue(session, queue)
    }

    /// `deinit` stops listening.
    ///
    /// The listener stays until it has answered the last question.
    isolated deinit {
      DASessionSetDispatchQueue(session, nil)
      queue.async { [listener] in withExtendedLifetime(listener) {} }
    }
  }
#endif
