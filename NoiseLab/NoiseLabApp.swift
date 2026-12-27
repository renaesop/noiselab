import SwiftUI

#if !RENDER
@main
struct NoiseLabApp: App {
    @StateObject private var model = LabModel()
    @Environment(\.scenePhase) private var scenePhase
    var body: some Scene {
        WindowGroup {
            Dashboard(model: model)
                .onAppear {
                    if model.mode == .demo {
                        model.startDemo()
                        #if DEBUG && targetEnvironment(simulator)
                        if UserDefaults.standard.string(forKey: "DemoPage") == "experiment" {
                            model.beginLab()
                        }
                        #endif
                    }
                }
                .onChange(of: scenePhase) { _, phase in
                    if phase != .active { model.stopLab(L("应用已离开前台，已停声")) }
                    if phase == .background { model.stop() }
                }
                .onDisappear { model.stop() }
                #if os(macOS)
                .frame(minWidth: 370, idealWidth: 402, maxWidth: 510, minHeight: 700, idealHeight: 830)
                #endif
        }
        #if os(macOS)
        .windowResizability(.contentSize)
        .windowStyle(.hiddenTitleBar)
        #endif
    }
}
#endif
