// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import PerchMac

MainActor.assumeIsolated {
    let app = NSApplication.shared, delegate = AppDelegate()
    app.delegate = delegate
    app.run()
}
