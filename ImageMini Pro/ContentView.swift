//
//  ContentView.swift
//  ImageMini Pro
//
//  Created by zhihao li on 9/28/24.
//

import Sparkle
import SwiftUI

struct ContentView: View {
    var updater: SPUUpdater

    var body: some View {
        MainView(updater: updater)
    }
}
