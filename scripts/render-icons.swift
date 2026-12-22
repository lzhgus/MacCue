#!/usr/bin/env swift
//
// render-icons.swift
//
// Renders MacCue's icon PNGs from the SVG sources in MacCue/Resources/IconSources.
// Uses WebKit (so gradients and SVG filters render exactly as in Safari) and
// CoreGraphics for exact-pixel output with real alpha. No third-party deps.
//
// Usage (from repo root):  swift scripts/render-icons.swift
//

import AppKit
import WebKit

// MARK: - Paths

let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let sources = root.appendingPathComponent("MacCue/Resources/IconSources")
let assets = root.appendingPathComponent("MacCue/Assets.xcassets")
let appIconSVG = sources.appendingPathComponent("AppIcon.svg")
let menuBarSVG = sources.appendingPathComponent("MenuBarIcon.svg")

guard FileManager.default.fileExists(atPath: appIconSVG.path),
      FileManager.default.fileExists(atPath: menuBarSVG.path) else {
    FileHandle.standardError.write("error: run from the repo root (IconSources SVGs not found)\n".data(using: .utf8)!)
    exit(1)
}

// MARK: - Run-loop helper (script has no app main loop)

func spin(until done: () -> Bool, timeout: TimeInterval = 30) {
    let deadline = Date().addingTimeInterval(timeout)
    while !done() {
        if Date() > deadline {
            FileHandle.standardError.write("error: timed out waiting for WebKit\n".data(using: .utf8)!)
            exit(1)
        }
        RunLoop.main.run(mode: .default, before: Date().addingTimeInterval(0.01))
    }
}

// MARK: - WebKit SVG rasterizer

final class LoadDelegate: NSObject, WKNavigationDelegate {
    var finished = false
    var error: Error?
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) { finished = true }
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        self.error = error; finished = true
    }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        self.error = error; finished = true
    }
}

_ = NSApplication.shared
NSApp.setActivationPolicy(.prohibited)

/// Snapshot an SVG with WebKit. `points` is the CSS size the SVG is laid out at;
/// the returned CGImage is points × backingScale pixels, with transparent background.
func snapshotSVG(_ svgURL: URL, points: CGFloat) -> CGImage {
    let svgData = try! Data(contentsOf: svgURL)
    let b64 = svgData.base64EncodedString()
    let html = """
    <!doctype html><html><head><style>
    html,body{margin:0;padding:0;background:transparent;overflow:hidden}
    img{display:block;width:\(points)px;height:\(points)px}
    </style></head><body><img src="data:image/svg+xml;base64,\(b64)"></body></html>
    """

    let webView = WKWebView(frame: NSRect(x: 0, y: 0, width: points, height: points))
    webView.setValue(false, forKey: "drawsBackground")
    let delegate = LoadDelegate()
    webView.navigationDelegate = delegate
    webView.loadHTMLString(html, baseURL: nil)
    spin(until: { delegate.finished })
    if let error = delegate.error {
        FileHandle.standardError.write("error: WebKit load failed: \(error)\n".data(using: .utf8)!)
        exit(1)
    }

    // Wait for the <img> to decode before snapshotting.
    var decoded = false
    webView.evaluateJavaScript("document.images[0].decode().then(()=>true)") { _, _ in decoded = true }
    spin(until: { decoded })
    RunLoop.main.run(until: Date().addingTimeInterval(0.1))

    let config = WKSnapshotConfiguration()
    config.rect = NSRect(x: 0, y: 0, width: points, height: points)
    config.snapshotWidth = NSNumber(value: Double(points))
    var result: NSImage?
    var snapError: Error?
    var done = false
    webView.takeSnapshot(with: config) { image, error in
        result = image; snapError = error; done = true
    }
    spin(until: { done })
    guard let image = result,
          let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
        FileHandle.standardError.write("error: snapshot failed: \(String(describing: snapError))\n".data(using: .utf8)!)
        exit(1)
    }
    return cg
}

// MARK: - CoreGraphics helpers

/// Redraw `image` into an exact `pixels` × `pixels` RGBA bitmap with high-quality resampling.
func resample(_ image: CGImage, to pixels: Int, background: CGColor? = nil) -> CGImage {
    let ctx = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpace(name: CGColorSpace.sRGB)!,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    let rect = CGRect(x: 0, y: 0, width: pixels, height: pixels)
    ctx.clear(rect)
    if let background {
        ctx.setFillColor(background)
        ctx.fill(rect)
    }
    ctx.interpolationQuality = .high
    ctx.draw(image, in: rect)
    return ctx.makeImage()!
}

/// Scale down in successive halvings (then a final step) for clean small sizes.
func downscale(_ image: CGImage, to pixels: Int) -> CGImage {
    var current = image
    while current.width / 2 >= pixels * 2 {
        current = resample(current, to: current.width / 2)
    }
    return resample(current, to: pixels)
}

func writePNG(_ image: CGImage, to url: URL) {
    let rep = NSBitmapImageRep(cgImage: image)
    rep.size = NSSize(width: image.width, height: image.height) // 72 dpi: pixel size == point size
    guard let data = rep.representation(using: .png, properties: [:]) else {
        FileHandle.standardError.write("error: PNG encode failed for \(url.path)\n".data(using: .utf8)!)
        exit(1)
    }
    try! data.write(to: url)
    print("wrote \(url.path.replacingOccurrences(of: root.path + "/", with: "")) (\(image.width)x\(image.height))")
}

// MARK: - Determine backing scale

let probe = snapshotSVG(menuBarSVG, points: 18)
let scale = max(1, probe.width / 18)

/// Render an SVG so the WebKit snapshot is exactly (or as close as possible to) `pixels` wide,
/// then normalize to exact pixel size.
func renderSVG(_ url: URL, pixels: Int) -> CGImage {
    let points = CGFloat(pixels) / CGFloat(scale)
    let raw = snapshotSVG(url, points: points)
    return raw.width == pixels ? resample(raw, to: pixels) : downscale(raw, to: pixels)
}

// MARK: - App icon

let master = renderSVG(appIconSVG, pixels: 1024)
// Supersampled master for the small sizes (2048 → halvings → N).
let supersampled = snapshotSVG(appIconSVG, points: CGFloat(2048 / scale))

writePNG(master, to: sources.appendingPathComponent("AppIcon.generated-preview.png"))
let appIconSet = assets.appendingPathComponent("AppIcon.appiconset")
for size in [16, 32, 64, 128, 256, 512, 1024] {
    let img = size == 1024 ? master : downscale(supersampled, to: size)
    writePNG(img, to: appIconSet.appendingPathComponent("app-icon-\(size).png"))
}
let settingsSet = assets.appendingPathComponent("SettingsAppIcon.imageset")
for size in [92, 184] {
    writePNG(downscale(supersampled, to: size), to: settingsSet.appendingPathComponent("settings-app-icon-\(size).png"))
}

// MARK: - Menu bar icon (rendered directly from SVG at each size)

let menuSet = assets.appendingPathComponent("MenuBarIcon.imageset")
for size in [18, 36] {
    writePNG(renderSVG(menuBarSVG, pixels: size), to: menuSet.appendingPathComponent("menu-bar-icon-\(size).png"))
}
let menuPreview = renderSVG(menuBarSVG, pixels: 144)
writePNG(menuPreview, to: sources.appendingPathComponent("MenuBarIcon.generated-preview.png"))
writePNG(resample(menuPreview, to: 144, background: CGColor(red: 1, green: 1, blue: 1, alpha: 1)),
         to: sources.appendingPathComponent("MenuBarIcon.generated-preview-on-white.png"))

print("done (backing scale \(scale))")
