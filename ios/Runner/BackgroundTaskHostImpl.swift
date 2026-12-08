import BackgroundTasks
import Foundation
import UIKit

/// Section 7's background execution, as two mechanisms behind one seam.
///
/// iOS gives a transfer two very different reprieves depending on version, and
/// the difference matters enough that the Dart side is told which it got:
///
/// - **`beginBackgroundTask`**, every supported version. Tens of seconds,
///   ended by the system without warning. Enough to close a file and write a
///   checkpoint; not enough to finish a download.
/// - **`BGContinuedProcessingTask`**, iOS 26 and later. Minutes, with the
///   system drawing its own progress UI. Submitted rather than requested: the
///   system decides when to run it, and it can be refused outright.
///
/// Both are best effort, which section 7 states plainly. The expiry handler is
/// therefore the important part of this file, not the request: when it fires
/// there is no time left to finish anything, and the only correct action is to
/// tell Dart to checkpoint.
///
/// Written against the API as documented and **not run on a device**: there is
/// no iOS machine in this project's environment. See KNOWN_LIMITATIONS.md.
final class BackgroundTaskHostImpl: NSObject, BackgroundTaskHost {

  /// The identifier declared in `BGTaskSchedulerPermittedIdentifiers`.
  ///
  /// A submit with an undeclared identifier throws, so these two must agree.
  static let taskIdentifier = "com.example.sambaGo.transfers"

  /// Tells Dart the reprieve is ending.
  var events: BackgroundTaskEvents?

  private var graceTask: UIBackgroundTaskIdentifier = .invalid
  private var continuedTask: BGContinuedProcessingTask?
  private var currentGrant: BackgroundGrant = .none

  func begin(title: String, detail: String) throws -> BackgroundGrant {
    // The grace period first, unconditionally. It is the floor: even when a
    // continued task is submitted, the system may not start it, and the
    // seconds between the app being backgrounded and that decision are
    // exactly when a checkpoint has to be writable.
    if graceTask == .invalid {
      graceTask = UIApplication.shared.beginBackgroundTask(
        withName: "SambaGo transfers"
      ) { [weak self] in
        // The system is reclaiming the app. Dart is told before the task is
        // ended, because ending it can suspend the process immediately.
        self?.notifyExpiring()
        self?.endGraceTask()
      }
    }
    currentGrant = graceTask == .invalid ? .none : .graceOnly

    if #available(iOS 26.0, *) {
      submitContinued(title: title, detail: detail)
    }
    return currentGrant
  }

  func progress(fraction: Double) throws {
    guard #available(iOS 26.0, *), let task = continuedTask else { return }
    task.progress.totalUnitCount = 100
    task.progress.completedUnitCount = Int64(
      (fraction.isFinite ? min(max(fraction, 0), 1) : 0) * 100
    )
  }

  func end() throws {
    if #available(iOS 26.0, *) {
      continuedTask?.setTaskCompleted(success: true)
      continuedTask = nil
    }
    endGraceTask()
    currentGrant = .none
  }

  func grant() throws -> BackgroundGrant {
    return currentGrant
  }

  /// Registers the continued-processing handler.
  ///
  /// Must happen before the app finishes launching, which is why it is called
  /// from `AppDelegate` rather than lazily on first use: registering after
  /// launch throws.
  @available(iOS 26.0, *)
  func register() {
    BGTaskScheduler.shared.register(
      forTaskWithIdentifier: Self.taskIdentifier,
      using: nil
    ) { [weak self] task in
      guard let continued = task as? BGContinuedProcessingTask else {
        task.setTaskCompleted(success: false)
        return
      }
      self?.continuedTask = continued
      self?.currentGrant = .continued
      continued.expirationHandler = { [weak self] in
        // Section 7: "it can expire, so checkpoint and resume on the next
        // foreground."
        self?.notifyExpiring()
        self?.continuedTask = nil
        self?.currentGrant = .none
        continued.setTaskCompleted(success: false)
      }
    }
  }

  @available(iOS 26.0, *)
  private func submitContinued(title: String, detail: String) {
    let request = BGContinuedProcessingTaskRequest(
      identifier: Self.taskIdentifier,
      title: title,
      subtitle: detail
    )
    // `.required` would ask the system to start it even on a device that is
    // thermally throttled or low on battery; a file transfer is not worth
    // that, and section 7 calls the whole thing best effort.
    request.strategy = .queue
    do {
      try BGTaskScheduler.shared.submit(request)
    } catch {
      // A refused submit is normal, not exceptional: the user may have
      // Background App Refresh off, or the system may be unwilling. The
      // grace period already granted stands, and `currentGrant` stays
      // `.graceOnly`, which is the honest answer.
      NSLog("SambaGo: the continued-processing task was refused")
    }
  }

  private func endGraceTask() {
    guard graceTask != .invalid else { return }
    UIApplication.shared.endBackgroundTask(graceTask)
    graceTask = .invalid
  }

  private func notifyExpiring() {
    // On the main thread: Pigeon's generated Flutter API is not thread-safe,
    // and an expiry handler runs on an arbitrary queue.
    DispatchQueue.main.async { [weak self] in
      self?.events?.onExpiring { _ in }
    }
  }
}
