import Cocoa
import FlutterMacOS

@main
class AppDelegate: FlutterAppDelegate {
  override func applicationDidFinishLaunching(_ notification: Notification) {
    super.applicationDidFinishLaunching(notification)
    if let mainMenu = NSApp.mainMenu {
      while mainMenu.numberOfItems > 1 {
        mainMenu.removeItem(at: 1)
      }
      if let appMenuItem = mainMenu.item(at: 0) {
        appMenuItem.title = "SD SSH Terminal & File Browser"
        appMenuItem.submenu?.title = "SD SSH Terminal & File Browser"
      }
    }
  }

  override func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
    return true
  }

  override func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
    return true
  }
}
