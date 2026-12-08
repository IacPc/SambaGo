import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate {

  /// Section 7's background execution. Held by the delegate because
  /// `BGTaskScheduler.register` must run before launch finishes, and because
  /// the task has to outlive any one Dart call.
  private let backgroundTask = BackgroundTaskHostImpl()

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    GeneratedPluginRegistrant.register(with: self)

    if let controller = window?.rootViewController as? FlutterViewController {
      let messenger = controller.binaryMessenger
      BackgroundTaskHostSetup.setUp(
        binaryMessenger: messenger,
        api: backgroundTask
      )
      backgroundTask.events = BackgroundTaskEvents(binaryMessenger: messenger)
    }

    // Before launch finishes, which is the API's requirement: registering a
    // BGTask handler afterwards throws.
    if #available(iOS 26.0, *) {
      backgroundTask.register()
    }

    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }
}
