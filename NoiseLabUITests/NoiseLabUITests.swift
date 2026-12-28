import XCTest

final class NoiseLabUITests: XCTestCase {
    private let app = XCUIApplication()

    override func setUpWithError() throws {
        continueAfterFailure = false
        app.launchArguments = ["-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN"]
        app.launch()
        XCTAssertTrue(app.buttons["模拟信号"].waitForExistence(timeout: 12))
        XCTAssertFalse(app.alerts.firstMatch.exists)
    }

    private func tap(_ name: String) {
        let button = app.buttons[name].firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 5), name)
        XCTAssertTrue(button.isEnabled, name)
        button.tap()
    }

    func testSpectrumAndHistory() {
        tap("构成")
        XCTAssertTrue(app.staticTexts["声音构成"].waitForExistence(timeout: 4))
        XCTAssertTrue(app.staticTexts["频带能量"].exists)
        tap("历史")
        XCTAssertTrue(app.staticTexts["测量历史"].waitForExistence(timeout: 4))
        tap("噪音热点")
        XCTAssertTrue(app.buttons["噪音热点"].firstMatch.isSelected)
        tap("记录")
        XCTAssertTrue(app.buttons["记录"].firstMatch.isSelected)
        tap("监测")
        XCTAssertTrue(app.buttons["开始实测"].exists)
        XCTAssertFalse(app.alerts.firstMatch.exists)
    }

    func testWeightingCanBeChangedAndRestored() {
        let meter = app.descendants(matching: .any).matching(
            NSPredicate(format: "label CONTAINS %@ AND label CONTAINS %@ AND label CONTAINS %@",
                        "模拟电平", "≈", "dB(A) · 未校准")
        ).firstMatch
        XCTAssertTrue(meter.waitForExistence(timeout: 4))
        tap("测量设置")
        XCTAssertTrue(app.buttons["A 计权"].waitForExistence(timeout: 4))
        XCTAssertTrue(app.buttons["A 计权"].isSelected)
        XCTAssertTrue(app.buttons["环境分贝"].isSelected)
        tap("未计权")
        XCTAssertTrue(app.buttons["未计权"].wait(for: \.isSelected, toEqual: true, timeout: 4))
        XCTAssertTrue(app.staticTexts["dB SPL · 未校准"].waitForExistence(timeout: 4))
        tap("完成")
        XCTAssertTrue(meter.waitForNonExistence(timeout: 4))
        let flat = app.descendants(matching: .any).matching(
            NSPredicate(format: "label CONTAINS %@", "dB SPL · 未校准")
        ).firstMatch
        XCTAssertTrue(flat.waitForExistence(timeout: 4))
        tap("测量设置")
        tap("A 计权")
        XCTAssertTrue(app.buttons["A 计权"].wait(for: \.isSelected, toEqual: true, timeout: 4))
        XCTAssertTrue(app.staticTexts["dB(A) · 未校准"].waitForExistence(timeout: 4))
        tap("完成")
        XCTAssertTrue(meter.waitForExistence(timeout: 4))
    }

    func testRawLevelCanBeEnabledAndRestored() {
        tap("测量设置")
        tap("原始 dBFS")
        XCTAssertTrue(app.staticTexts["dBFS · A"].waitForExistence(timeout: 4))
        tap("完成")
        let hint = app.descendants(matching: .any).matching(
            NSPredicate(format: "label CONTAINS %@", "越接近 0，声音越响")
        ).firstMatch
        XCTAssertTrue(hint.waitForExistence(timeout: 4))
        tap("测量设置")
        tap("环境分贝")
        XCTAssertTrue(app.staticTexts["dB(A) · 未校准"].waitForExistence(timeout: 4))
        tap("完成")
        XCTAssertTrue(hint.waitForNonExistence(timeout: 4))
    }

    func testSilentExperimentFinishes() {
        tap("实验")
        tap("运行无声模拟")
        XCTAssertTrue(app.buttons["停止模拟"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.staticTexts["复测完成，已停声"].waitForExistence(timeout: 15))
        XCTAssertTrue(app.buttons["运行无声模拟"].isEnabled)
        XCTAssertFalse(app.buttons["立即停声"].exists)
        tap("运行无声模拟")
        tap("停止模拟")
        XCTAssertTrue(app.staticTexts["已手动停止"].waitForExistence(timeout: 4))
    }

    func testSilentExperimentStopsOnTabChange() {
        tap("实验")
        tap("运行无声模拟")
        tap("停止模拟")
        XCTAssertTrue(app.staticTexts["已手动停止"].waitForExistence(timeout: 4))
        tap("运行无声模拟")
        tap("监测")
        tap("实验")
        XCTAssertTrue(app.staticTexts["切换页面，已停声"].waitForExistence(timeout: 4))
        XCTAssertFalse(app.buttons["停止模拟"].exists)
    }

    #if targetEnvironment(simulator)
    #if NOISELAB_DENIED_MIC
    // Run only on a disposable simulator preconfigured to deny microphone access.
    func testMicrophoneDenialKeepsSilentExperimentAvailable() {
        tap("开始实测")
        let alert = app.alerts["测量提示"]
        XCTAssertTrue(alert.waitForExistence(timeout: 5))
        XCTAssertTrue(alert.buttons["前往设置"].exists)
        alert.buttons["知道了"].tap()
        XCTAssertTrue(app.buttons["模拟信号"].waitForExistence(timeout: 4))
        tap("实验")
        tap("运行无声模拟")
        tap("停止模拟")
        XCTAssertTrue(app.staticTexts["已手动停止"].waitForExistence(timeout: 4))
        tap("历史")
        XCTAssertTrue(app.staticTexts["暂无测量记录"].waitForExistence(timeout: 4))
    }
    #endif

    func testBackgroundDisarmsExperimentUntilExplicitRestart() {
        tap("实验")
        tap("运行无声模拟")
        XCTAssertTrue(app.buttons["停止模拟"].waitForExistence(timeout: 3))
        XCUIDevice.shared.press(.home)
        XCTAssertTrue(app.wait(for: .runningBackground, timeout: 5))
        app.activate()
        XCTAssertTrue(app.buttons["已暂停"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["停止模拟"].exists)
        XCTAssertFalse(app.buttons["立即停声"].exists)
        tap("已暂停")
        tap("使用模拟信号（不发声）")
        tap("运行无声模拟")
        tap("停止模拟")
        XCTAssertTrue(app.staticTexts["已手动停止"].waitForExistence(timeout: 4))
    }

    func testOpenSampleMeasurementAndFilterHotspots() {
        app.launchArguments += ["-DemoPage", "history"]
        app.launch()
        let reading = app.buttons.matching(NSPredicate(format: "label CONTAINS %@ AND label CONTAINS %@", "dB(A) · 未校准", "≈")).firstMatch
        XCTAssertTrue(reading.waitForExistence(timeout: 8))
        reading.tap()
        XCTAssertTrue(app.navigationBars["测量详情"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["频带能量"].exists)
        XCTAssertTrue(app.staticTexts["测量时段天气"].exists)
        tap("完成")
        tap("全部时间")
        tap("最近 7 天")
        XCTAssertTrue(app.buttons["最近 30 天"].waitForNonExistence(timeout: 4))
        tap("噪音热点")
        let group = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "2 次测量")).firstMatch
        XCTAssertTrue(group.waitForExistence(timeout: 6))
        XCTAssertTrue(app.buttons["最近 7 天"].exists)
    }
    #endif

    #if NOISELAB_DEVICE_MIC && !targetEnvironment(simulator)
    // Explicit opt-in on a physical device. Do not save readings or consent to sound.
    func testMicrophoneCanRestartWithoutDroppingInput() {
        for pass in 0..<2 {
            tap("开始实测")
            XCTAssertTrue(app.buttons["实测中"].waitForExistence(timeout: 5))
            let elapsed = app.staticTexts.matching(NSPredicate(format: "label MATCHES %@", "00:0[3-9]")).firstMatch
            XCTAssertTrue(elapsed.waitForExistence(timeout: 10))
            XCTAssertFalse(app.alerts.firstMatch.exists)
            let live = app.descendants(matching: .any).matching(
                NSPredicate(format: "label CONTAINS %@ AND label CONTAINS %@ AND label CONTAINS %@",
                            "环境声级 · 粗估", "≈", "dB(A) · 未校准")
            ).firstMatch
            XCTAssertTrue(live.waitForExistence(timeout: 4))
            XCTAssertTrue(app.buttons["停止并保存"].exists)
            if pass == 0 {
                tap("实验")
                if app.buttons["查看启动条件"].waitForExistence(timeout: 2) {
                    tap("查看启动条件")
                    XCTAssertTrue(app.alerts["实验准备"].waitForExistence(timeout: 3))
                    tap("知道了")
                } else {
                    tap("开始干涉实验")
                    tap("取消")
                }
                tap("监测")
            }
            tap("实测中")
            tap("使用模拟信号（不发声）")
            XCTAssertTrue(app.buttons["模拟信号"].waitForExistence(timeout: 4))
        }
    }
    #endif
}
