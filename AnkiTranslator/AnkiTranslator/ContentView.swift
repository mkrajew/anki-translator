//
//  ContentView.swift
//  AnkiTranslator
//
//  Created by Mateusz Krajewski on 19/12/2026.
//

import SwiftUI
import AnkiCore

struct ContentView: View {
    var body: some View {
        VStack {
            Image(systemName: "globe")
                .imageScale(.large)
                .foregroundStyle(.tint)
            Text("Anki Translator \(AnkiCore.version)")
        }
        .padding()
    }
}

#Preview {
    ContentView()
}
