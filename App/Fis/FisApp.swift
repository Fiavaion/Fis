import FisAR
import FisUI
import SwiftUI

@main
struct FisApp: App {
    /// A file, `fis://` link or https link the system asked us to open.
    @State private var incoming: URL?
    @State private var store: LibraryStore

    init() {
        #if DEBUG
        UITestSupport.prepareIfRequested()
        #endif
        _store = State(initialValue: LibraryStore())
        GLBSupport.install()
    }

    var body: some SwiftUI.Scene {
        WindowGroup {
            RootView(store: store, incoming: $incoming)
                .onOpenURL { incoming = $0 }
        }
    }
}
