//
//  myPanelApp.swift
//  myPanel
//
//  Created by Shylock Wolf on 2025/11/16.
//

import SwiftUI

@main
struct myPanelApp: App {
    @AppStorage(PanelLanguage.preferenceKey) private var language = PanelLanguage.chinese

    var body: some Scene {
        WindowGroup("myPanel") {
            ContentView(language: $language)
                .environment(\.panelLanguage, language)
                .environment(\.locale, language.locale)
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentMinSize)
        .defaultSize(width: ContentView.compactWidth, height: ContentView.defaultHeight)
    }
}
