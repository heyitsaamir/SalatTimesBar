//
//  SalatTimeBarApp.swift
//  SalatTimeBar
//
//  Created by Aamir Jawaid on 8/2/23.
//

import SwiftUI
import Sparkle

@main
struct SalatTimeBarApp: App {
    @StateObject var vm = AthanTimings.shared
    @UserSetting(\.address) var address
    @UserSetting(\.salatSchool) var salatSchool
    @UserSetting(\.latitude) var latitude
        
    init() {
        SPUStandardUpdaterController.shared.startUpdater()
    }
    
    var body: some Scene {
        MenuBarExtra {
            PopupWindow().environmentObject(vm)
        } label: {
            AppIcon().environmentObject(vm).task {
                vm.refresh()
            }
        }
        .menuBarExtraStyle(.window)
        .onChange(of: address) {
            vm.refresh()
        }.onChange(of: salatSchool) {
            vm.refresh()
        }.onChange(of: latitude) {
            vm.refresh()
        }
        
        Window("Settings", id: "UserSettings", content: {
            UserSettingsContentView().frame(width: 700, height: 520)
        }).windowResizability(.contentSize).windowStyle(.hiddenTitleBar)
    }
}
