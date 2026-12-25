import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    flutterViewController.backgroundColor = .clear
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    RegisterGeneratedPlugins(registry: flutterViewController)

    super.awakeFromNib()

    // Frameless / full-size content view with native traffic lights
    self.styleMask.insert(.fullSizeContentView)
    self.titleVisibility = .hidden
    self.titlebarAppearsTransparent = true
    self.isOpaque = false
    self.backgroundColor = .clear
    self.isMovableByWindowBackground = false
    self.minSize = NSSize(width: 860, height: 560)

    let windowChannel = FlutterMethodChannel(
      name: "sd_ssh_terminal/window",
      binaryMessenger: flutterViewController.engine.binaryMessenger
    )
    windowChannel.setMethodCallHandler { [weak self] call, result in
      switch call.method {
      case "startDragging":
        if let event = NSApp.currentEvent {
          self?.performDrag(with: event)
        }
        result(nil)
      case "setCornerCursor":
        let positionName = call.arguments as? String ?? ""
        if #available(macOS 15.0, *) {
          let position: NSCursor.FrameResizePosition
          switch positionName {
          case "topLeft":
            position = .topLeft
          case "topRight":
            position = .topRight
          case "bottomLeft":
            position = .bottomLeft
          case "bottomRight":
            position = .bottomRight
          default:
            position = .bottomRight
          }
          NSCursor.frameResize(position: position, directions: .all).set()
        } else {
          NSCursor.crosshair.set()
        }
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }
}
