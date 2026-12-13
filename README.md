# 6x0k Space — iOS Jailbreak Edition

A native iOS implementation of **6x0k Space** for jailbroken devices, packaged as a Debian (`.deb`) package.

6x0k Space brings the functionality of the original Chrome extension to iOS by running its JavaScript components inside a native `WKWebView`, supported by a custom Objective-C bridge that replaces Chrome's background service worker.

The goal is to provide a standalone iOS application for [MovieStarPlanet 2](https://www.moviestarplanet2.com/) without requiring Chrome or a browser extension.

---

## Overview

The original 6x0k Space extension was designed to run inside Chrome and relies on browser-specific APIs such as `chrome.runtime`, `chrome.storage` and `chrome.debugger`.

Since these APIs are not natively available in iOS `WKWebView`, this project implements a compatibility layer that translates supported extension calls into native iOS functionality.

### How it works

```text
┌─────────────────────────────────────┐
│          Native iOS Application     │
│          Objective-C / UIKit        │
│                                     │
│  ┌───────────────────────────────┐  │
│  │            WKWebView          │  │
│  │                               │  │
│  │     MovieStarPlanet 2         │  │
│  │                               │  │
│  │  ┌─────────────────────────┐  │  │
│  │  │      Injected Scripts   │  │  │
│  │  │                         │  │  │
│  │  │  bridge.js              │  │  │
│  │  │  seed.js                │  │  │
│  │  │  stub.js                │  │  │
│  │  │  boot.js                │  │  │
│  │  │  app.js                 │  │  │
│  │  └─────────────────────────┘  │  │
│  └───────────────────────────────┘  │
│                                     │
│          XbBridge (Native)          │
│                                     │
│  Native APIs / Data / Timers        │
└─────────────────────────────────────┘
```

All JavaScript components are injected using `WKUserScript` at `document_start`, allowing the extension logic to initialize before the website finishes loading.

---

## Features & Implementation

| Component | Implementation |
|---|---|
| `chrome.runtime` | Custom JavaScript compatibility bridge |
| `chrome.storage` | LocalStorage-based storage shim |
| `xb:boot` | Native deferred boot response |
| `xb:pack` / `xb:catalog` | Local JSON data packages |
| `xb:home` / `xb:prefetch` | Bundled data loading |
| `xb-clipboard-write` | Native iOS `UIPasteboard` |
| `xbAgSchedule` | Native `NSTimer` scheduling |
| `xbAgClear` | Native timer cancellation |
| `xb:injectMain` | Dynamic `app.js` injection |
| `chrome.debugger` | Best-effort DOM event fallback |

### Native Bridge

`XbBridge.m` replaces the functionality previously handled by the Chrome background service worker (`bg.js`).

It communicates between the injected JavaScript environment and native iOS components, handling supported requests, data delivery, clipboard operations and scheduled events.

### JavaScript Injection

The original extension scripts are bundled with the application:

- `bridge.js` — New compatibility layer for Chrome APIs.
- `seed.js` — Original initialization script.
- `stub.js` — Original authentication token interception logic.
- `boot.js` — Original extension bootstrap.
- `app.js` — Complete 6x0k Space application logic.

The original extension logic is preserved rather than rewritten for iOS.

---

## Known Limitations

### Chrome DevTools Protocol (CDP)

The original extension uses `chrome.debugger` and the Chrome DevTools Protocol to simulate mouse clicks through `Input.dispatchMouseEvent`.

This functionality is not directly supported by Apple's `WKWebView`.

As a result, the native implementation uses a best-effort alternative:

```javascript
document.elementFromPoint(x, y)
```

Combined with synthetic mouse and touch events.

**What this means:**

- Standard HTML elements can receive simulated events.
- Some interactions may work differently from Chrome.
- Canvas and WebGL interactions are not reliably supported.
- System-level mouse input is not available through this implementation.

Most API-based functionality remains independent of this limitation.

---

## Building

There are two supported build methods.

### GitHub Actions (Recommended)

1. Push the repository to GitHub.
2. Open the **Actions** tab.
3. Select the `Build .deb` workflow.
4. Click **Run workflow**.
5. Download the `6x0k-space-deb` artifact after the workflow completes.

The workflow automatically:

- Sets up the Theos build environment.
- Installs the required iOS SDK.
- Compiles the Objective-C application.
- Packages the application as a Debian package.

Build environment: `macos-14`

### Local Build (macOS)

**Requirements:**
- macOS
- Xcode and iOS SDK
- Theos
- `ldid`
- `dpkg`
- `xz`

Install dependencies:

```bash
brew install ldid dpkg xz
```

Install Theos:

```bash
git clone --recursive https://github.com/theos/theos.git $HOME/theos
export THEOS=$HOME/theos
```

Configure the iOS SDK:

```bash
mkdir -p $HOME/theos/sdks

ln -sfn "$(xcrun --sdk iphoneos --show-sdk-path)" \
$HOME/theos/sdks/iPhoneOS.sdk
```

Build the package:

```bash
cd ios

make clean package FINALPACKAGE=1
```

The resulting `.deb` package will be available in:

```text
ios/packages/
```

---

## Installation

Transfer the generated `.deb` package to your jailbroken device.

Install it using one of the following package managers:

- Sileo
- Zebra
- Filza

Alternatively, install through SSH:

```bash
dpkg -i com.6x0k.xbspace_*.deb
uicache -a
```

The application is installed to:

```text
/Applications/XbSpace.app
```

After installation, the app should appear on your iOS home screen.

---

## Rootless Jailbreak Support

The default configuration builds a rootful package:

```text
Architecture: iphoneos-arm
```

For rootless jailbreak environments such as Dopamine or palera1n rootless, build using:

```bash
make package FINALPACKAGE=1 THEOS_PACKAGE_SCHEME=rootless
```

---

## Configuration

The following settings can be modified in `XbWebViewController.m`:

| Setting | Description |
|---|---|
| `kHomeURL` | Website loaded when the application starts |
| `kDesktopUserAgent` | User-Agent used by the WKWebView |

The application icon can be customized by adding the required icon assets under `Resources/` and registering them in `Info.plist`.

---

## Project Structure

```text
ios/
├── .github/
│   └── workflows/
│       └── build.yml
│
├── Resources/
│   ├── d1.json
│   ├── d2.json
│   ├── d3.json
│   └── JavaScript/
│       ├── bridge.js
│       ├── seed.js
│       ├── stub.js
│       ├── boot.js
│       └── app.js
│
├── XbBridge.h
├── XbBridge.m
├── XbWebViewController.h
├── XbWebViewController.m
├── Info.plist
├── Makefile
└── packages/
```

*Actual filenames and directory locations may vary depending on the repository layout.*

---

## Disclaimer

This project is an unofficial third-party implementation and is not affiliated with, endorsed by, or associated with MovieStarPlanet or its developers.

A jailbroken device is required to install and run the packaged application.

Compatibility with different iOS versions and jailbreak environments may vary. Testing on a real device is strongly recommended, particularly for authentication and API-dependent functionality.

---

**Developed by 6x0k**

Part of the 6x0k Space project.
