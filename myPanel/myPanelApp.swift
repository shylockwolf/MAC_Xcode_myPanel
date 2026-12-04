//
//  myPanelApp.swift
//  myPanel
//
//  Created by Shylock Wolf on 2025/11/16.
//

import SwiftUI

@main
struct myPanelApp: App {
    var body: some Scene {
        WindowGroup("myPanel") {
            ContentView()
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentMinSize)
        .defaultSize(width: ContentView.compactWidth, height: ContentView.defaultHeight)
    }
}
