import AppKit
import DownloadAppUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
  private var controller: DownloadWindowController?

  func applicationDidFinishLaunching(_ notification: Notification) {
    let menu = NSMenu()
    let application = NSMenuItem()
    application.submenu = NSMenu()
    application.submenu?.addItem(
      withTitle: "Quit Mac Download Manager", action: #selector(NSApplication.terminate(_:)),
      keyEquivalent: "q"
    )
    let edit = NSMenuItem()
    edit.submenu = NSMenu(title: "Edit")
    for (title, selector, key) in [
      ("Cut", "cut:", "x"), ("Copy", "copy:", "c"), ("Paste", "paste:", "v"),
      ("Select All", "selectAll:", "a"),
    ] {
      edit.submenu?.addItem(
        withTitle: title, action: NSSelectorFromString(selector), keyEquivalent: key)
    }
    menu.addItem(application)
    menu.addItem(edit)
    NSApp.mainMenu = menu

    do {
      let destination = try FileManager.default.url(
        for: .downloadsDirectory, in: .userDomainMask, appropriateFor: nil, create: true
      )
      let client = try DownloadClient(bundle: .main, destination: destination)
      controller = DownloadWindowController(client: client, destination: destination)
      controller?.showWindow(nil)
      NSApp.activate()
    } catch {
      NSAlert(error: error).runModal()
      NSApp.terminate(nil)
    }
  }

  func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows visible: Bool)
    -> Bool
  {
    if !visible { controller?.showWindow(nil) }
    return true
  }
}

let application = NSApplication.shared
let delegate = AppDelegate()
application.setActivationPolicy(.regular)
application.delegate = delegate
application.run()
