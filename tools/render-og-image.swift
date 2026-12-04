// Draws site/og.png, the 1200x630 picture that shows when a link to the website is shared.
// It is made from the website's own demo (sample data only), offscreen, with a fixed clock.
// Run again after changing the demo's look:
//   swift tools/render-og-image.swift site/index.html site/og.png
import AppKit
import WebKit

let args = CommandLine.arguments
@MainActor final class Maker: NSObject, WKNavigationDelegate {
    let web: WKWebView
    let window = NSWindow(contentRect: NSRect(x: -30000, y: 0, width: 1400, height: 900), styleMask: [.borderless], backing: .buffered, defer: false)
    override init() {
        let config = WKWebViewConfiguration()
        let early = "(function(){ var R = Date, fixed = new R(2026, 11, 3, 9, 41).getTime(); function D(){ var a = arguments; if (!(this instanceof D)) return new R(fixed).toString(); return a.length === 0 ? new R(fixed) : new (Function.prototype.bind.apply(R, [null].concat([].slice.call(a))))(); } D.prototype = R.prototype; D.now = function(){ return fixed; }; D.UTC = R.UTC; D.parse = R.parse; window.Date = D; })();"
        config.userContentController.addUserScript(WKUserScript(source: early, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        web = WKWebView(frame: NSRect(x: 0, y: 0, width: 1400, height: 900), configuration: config)
        super.init()
    }
    func start() {
        window.contentView = web
        web.navigationDelegate = self
        web.loadFileURL(URL(fileURLWithPath: args[1]), allowingReadAccessTo: URL(fileURLWithPath: args[1]).deletingLastPathComponent())
    }
    nonisolated func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        Task { @MainActor in
            do {
                try await Task.sleep(for: .seconds(2))
                let compose = """
                (function(){
                  document.documentElement.setAttribute('data-theme', 'dark');
                  document.querySelector('[data-ap=dark]').click();
                  var st = document.createElement('style'); st.textContent = '.track{transition:none !important}'; document.head.appendChild(st);
                  document.querySelector('[data-act=next]').click();
                  var stage = document.createElement('div');
                  stage.className = 'mock'; stage.setAttribute('data-appearance', 'dark');
                  stage.style.cssText = 'position:fixed;left:0;top:0;width:1200px;height:630px;z-index:9999;border-radius:0;padding:0;min-width:0';
                  var bar = document.querySelector('#mock .menubar').cloneNode(true);
                  bar.style.height = '34px'; bar.style.fontSize = '14px'; bar.style.padding = '0 18px';
                  stage.appendChild(bar);
                  var text = document.createElement('div');
                  text.style.cssText = 'position:absolute;left:52px;top:158px;width:580px;color:#fff';
                  text.innerHTML = '<div style="display:flex;align-items:center;gap:12px;font-family:var(--display);font-weight:700;font-size:26px;margin-bottom:26px">' + document.querySelector('.brand').innerHTML + '</div>'
                    + '<div style="font-family:var(--display);font-weight:800;font-size:49px;line-height:1.12;letter-spacing:-.02em;white-space:nowrap">Your GitHub year,<br>right in your menu bar</div>'
                    + '<div style="font-size:24px;line-height:1.4;margin-top:22px;color:#d7e3df">Your streak, your year and your favorite developers, one click away.</div>'
                    + '<div style="font-size:19px;margin-top:26px;color:#d7e3df;opacity:.85">Free Mac app · private · no account</div>';
                  stage.appendChild(text);
                  var mark = text.querySelector('.mark'); if (mark){ mark.style.transform = 'scale(1.5)'; mark.style.margin = '0 8px 0 6px'; }
                  var pop = document.getElementById('popover');
                  var holder = document.createElement('div');
                  holder.style.cssText = 'position:absolute;right:20px;top:50px';
                  holder.appendChild(pop); stage.appendChild(holder);
                  document.body.appendChild(stage);
                  return pop.getBoundingClientRect().width + 'x' + pop.getBoundingClientRect().height + ' ' + pop.querySelector('.slide:nth-child(2) .name').textContent;
                })()
                """
                print("composed: \(try await self.web.evaluateJavaScript(compose) ?? "nil")")
                try await Task.sleep(for: .seconds(1))
                let config = WKSnapshotConfiguration()
                config.rect = CGRect(x: 0, y: 0, width: 1200, height: 630)
                let image = try await self.web.takeSnapshot(configuration: config)
                // Exactly 1200x630 pixels, whatever the screen's scale, and no color profile or other metadata.
                let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 1200, pixelsHigh: 630, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
                NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
                NSGraphicsContext.current?.imageInterpolation = .high
                image.draw(in: NSRect(x: 0, y: 0, width: 1200, height: 630), from: .zero, operation: .copy, fraction: 1)
                NSGraphicsContext.current?.flushGraphics()
                try rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: args[2]))
                print("wrote \(args[2]) \(rep.pixelsWide)x\(rep.pixelsHigh)")
                exit(0)
            } catch { fputs("Failed: \(error)\n", stderr); exit(1) }
        }
    }
}
MainActor.assumeIsolated {
    let app = NSApplication.shared
    app.setActivationPolicy(.prohibited)
    let m = Maker()
    m.start()
    DispatchQueue.main.asyncAfter(deadline: .now() + 60) { fputs("Timed out after 60 s\n", stderr); exit(2) }
    withExtendedLifetime(m) { app.run() }
}
