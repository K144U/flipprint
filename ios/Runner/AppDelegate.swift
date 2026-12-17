import Flutter
import PDFKit
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    if let url = launchOptions?[.url] as? URL {
      FlipPrintIosBridge.shared.handleIncomingUrl(url)
    }
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  override func application(
    _ app: UIApplication,
    open url: URL,
    options: [UIApplication.OpenURLOptionsKey: Any] = [:]
  ) -> Bool {
    FlipPrintIosBridge.shared.handleIncomingUrl(url)
    return true
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    FlipPrintIosBridge.shared.register(with: engineBridge.applicationRegistrar.messenger())
  }
}

/// Native iOS lossless PDF splitting (PDFKit), AirPrint (UIPrintInteractionController),
/// and "Open In / Share -> FlipPrint" bridge.
final class FlipPrintIosBridge: NSObject, FlutterStreamHandler {
  static let shared = FlipPrintIosBridge()

  private let methodChannelName = "org.flipprint.flipprint/duplex"
  private let eventChannelName = "org.flipprint.flipprint/incoming_pdf"
  private let workerQueue = DispatchQueue(label: "org.flipprint.pdfworker", qos: .userInitiated)

  private var eventSink: FlutterEventSink?
  private var pendingIncoming: [String: String]?
  private var registered = false

  func register(with messenger: FlutterBinaryMessenger) {
    guard !registered else { return }
    registered = true

    let methodChannel = FlutterMethodChannel(
      name: methodChannelName,
      binaryMessenger: messenger
    )
    methodChannel.setMethodCallHandler { [weak self] call, result in
      self?.handleMethodCall(call, result: result)
    }

    let eventChannel = FlutterEventChannel(
      name: eventChannelName,
      binaryMessenger: messenger
    )
    eventChannel.setStreamHandler(self)
  }

  func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink) -> FlutterError? {
    self.eventSink = events
    return nil
  }

  func onCancel(withArguments arguments: Any?) -> FlutterError? {
    self.eventSink = nil
    return nil
  }

  func handleIncomingUrl(_ url: URL) {
    let accessing = url.startAccessingSecurityScopedResource()
    defer {
      if accessing {
        url.stopAccessingSecurityScopedResource()
      }
    }

    let fileManager = FileManager.default
    let cacheDir = fileManager.urls(for: .cachesDirectory, in: .userDomainMask).first!
    let incomingDir = cacheDir.appendingPathComponent("incoming", isDirectory: true)
    try? fileManager.createDirectory(at: incomingDir, withIntermediateDirectories: true)

    let displayName = url.lastPathComponent.isEmpty ? "Document.pdf" : url.lastPathComponent
    let destUrl = incomingDir.appendingPathComponent("shared_\(Int(Date().timeIntervalSince1970 * 1000)).pdf")

    do {
      if fileManager.fileExists(atPath: destUrl.path) {
        try fileManager.removeItem(at: destUrl)
      }
      try fileManager.copyItem(at: url, to: destUrl)
      let payload: [String: String] = [
        "filePath": destUrl.path,
        "displayName": displayName,
        "source": "ios_open_in",
      ]
      DispatchQueue.main.async {
        if let sink = self.eventSink {
          sink(payload)
        } else {
          self.pendingIncoming = payload
        }
      }
    } catch {
      // Ignore unreadable external URL safely
    }
  }

  private func handleMethodCall(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let args = call.arguments as? [String: Any]

    switch call.method {
    case "consumeInitialIncomingPdf":
      let payload = pendingIncoming
      pendingIncoming = nil
      result(payload)

    case "inspectPdf":
      guard let filePath = args?["filePath"] as? String else {
        result(FlutterError(code: "INVALID_ARGS", message: "filePath is required", details: nil))
        return
      }
      workerQueue.async {
        let url = URL(fileURLWithPath: filePath)
        let attrs = try? FileManager.default.attributesOfItem(atPath: filePath)
        let fileSize = (attrs?[.size] as? NSNumber)?.int64Value ?? 0
        guard let doc = PDFDocument(url: url) else {
          DispatchQueue.main.async {
            result(FlutterError(code: "INSPECT_ERROR", message: "Could not open PDF document.", details: nil))
          }
          return
        }
        let payload: [String: Any] = [
          "displayName": url.lastPathComponent,
          "pageCount": doc.pageCount,
          "fileSizeBytes": fileSize,
          "isEncrypted": doc.isLocked || doc.isEncrypted,
        ]
        DispatchQueue.main.async { result(payload) }
      }

    case "renderThumbnail":
      guard let filePath = args?["filePath"] as? String else {
        result(FlutterError(code: "INVALID_ARGS", message: "filePath is required", details: nil))
        return
      }
      let pageIndex = (args?["pageIndex"] as? Int) ?? 0
      let maxWidth = CGFloat((args?["maxWidth"] as? Int) ?? 360)
      workerQueue.async {
        guard let doc = PDFDocument(url: URL(fileURLWithPath: filePath)),
              let page = doc.page(at: pageIndex) else {
          DispatchQueue.main.async { result(nil) }
          return
        }
        let bounds = page.bounds(for: .mediaBox)
        let ratio = bounds.width > 0 ? (bounds.height / bounds.width) : 1.414
        let size = CGSize(width: maxWidth, height: max(1, maxWidth * ratio))
        let image = page.thumbnail(of: size, for: .mediaBox)
        let data = image.pngData()
        DispatchQueue.main.async {
          result(data.map { FlutterStandardTypedData(bytes: $0) })
        }
      }

    case "buildPassPdf":
      guard let sourcePath = args?["sourcePath"] as? String,
            let outputPath = args?["outputPath"] as? String,
            let rawPages = args?["pages"] as? [[String: Any]] else {
        result(FlutterError(code: "INVALID_ARGS", message: "Missing arguments", details: nil))
        return
      }
      workerQueue.async {
        guard let sourceDoc = PDFDocument(url: URL(fileURLWithPath: sourcePath)) else {
          DispatchQueue.main.async {
            result(FlutterError(code: "BUILD_ERROR", message: "Could not open source PDF.", details: nil))
          }
          return
        }

        let defaultBounds = sourceDoc.page(at: 0)?.bounds(for: .mediaBox)
          ?? CGRect(x: 0, y: 0, width: 595.2, height: 841.8) // A4
        let outputDoc = PDFDocument()

        for (outIndex, spec) in rawPages.enumerated() {
          let rotation = (spec["rotation"] as? Int) ?? 0
          if let srcIndex = spec["sourceIndex"] as? Int {
            guard let pageCopy = sourceDoc.page(at: srcIndex)?.copy() as? PDFPage else {
              DispatchQueue.main.async {
                result(FlutterError(code: "BUILD_ERROR", message: "Invalid page index \(srcIndex)", details: nil))
              }
              return
            }
            if rotation != 0 {
              pageCopy.rotation = ((pageCopy.rotation + rotation) % 360 + 360) % 360
            }
            outputDoc.insert(pageCopy, at: outIndex)
          } else {
            // Insert blank page with matching dimensions
            if let blankPage = Self.makeBlankPdfPage(bounds: defaultBounds) {
              outputDoc.insert(blankPage, at: outIndex)
            }
          }
        }

        let outUrl = URL(fileURLWithPath: outputPath)
        try? FileManager.default.createDirectory(
          at: outUrl.deletingLastPathComponent(),
          withIntermediateDirectories: true
        )
        let ok = outputDoc.write(to: outUrl)
        DispatchQueue.main.async {
          if ok {
            result(outputPath)
          } else {
            result(FlutterError(code: "BUILD_ERROR", message: "Failed saving pass PDF.", details: nil))
          }
        }
      }

    case "printPdf":
      guard let pdfPath = args?["pdfPath"] as? String else {
        result(FlutterError(code: "INVALID_ARGS", message: "pdfPath is required", details: nil))
        return
      }
      let jobName = (args?["jobName"] as? String) ?? "FlipPrint Document"
      let fileUrl = URL(fileURLWithPath: pdfPath)
      guard UIPrintInteractionController.canPrint(fileUrl) else {
        result(FlutterError(code: "PRINT_ERROR", message: "iOS AirPrint cannot print this PDF.", details: nil))
        return
      }

      DispatchQueue.main.async {
        let controller = UIPrintInteractionController.shared
        let printInfo = UIPrintInfo(dictionary: nil)
        printInfo.outputType = .general
        printInfo.jobName = jobName
        printInfo.duplex = .none
        controller.printInfo = printInfo
        controller.printingItem = fileUrl
        controller.present(animated: true) { _, completed, error in
          if let error = error {
            result(FlutterError(code: "PRINT_ERROR", message: error.localizedDescription, details: nil))
          } else {
            result(completed)
          }
        }
      }

    case "openPrintSettings":
      result(false)

    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private static func makeBlankPdfPage(bounds: CGRect) -> PDFPage? {
    let renderer = UIGraphicsPDFRenderer(bounds: bounds)
    let data = renderer.pdfData { ctx in
      ctx.beginPage()
    }
    return PDFDocument(data: data)?.page(at: 0)
  }
}
