#if MEASURE
    // Only in a build made with -DMEASURE, never in the app people get. Walks through the app on made-up data and
    // prints what each step costs, so that two versions can be compared in the same way without anyone clicking.
    import AppKit
    import Darwin
    import PersistenceKit
    import SwiftUI

    final class Measurement {
        private struct Usage {
            var processor = 0.0
            var wakeups = 0.0
            var energy = 0.0
            var memory = 0.0
            let date = ContinuousClock.now

            init() {
                var info = rusage_info_v6()
                _ = withUnsafeMutablePointer(to: &info) {
                    $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) {
                        proc_pid_rusage(getpid(), RUSAGE_INFO_V6, $0)
                    }
                }
                var base = mach_timebase_info()
                mach_timebase_info(&base)
                let ticks = Double(info.ri_user_time + info.ri_system_time)
                processor = ticks * Double(base.numer) / Double(base.denom) / 1e9
                wakeups = Double(info.ri_pkg_idle_wkups + info.ri_interrupt_wkups)
                energy = Double(info.ri_energy_nj) / 1e6
                memory = Double(info.ri_phys_footprint) / 1_048_576
            }
        }

        private let container: AppContainer
        /// The longest time the main thread was busy without a pause.
        private var longest = 0.0
        private var wokeAt = CACurrentMediaTime()

        init(container: AppContainer) { self.container = container }

        func run() async {
            setvbuf(stdout, nil, _IOLBF, 0)
            watchMainThread()
            print("MEASURE start \(Self.sinceLaunch() * 1000) ms from launch to a running app")
            closeWindow()
            await pause(8)
            if ProcessInfo.processInfo.environment["PLAYER_ONLY"] != nil {
                await play()
                print("MEASURE done")
                NSApp.terminate(nil)
            }
            await measure("closed window, resting", 60)
            await fill()
            await measure("closed window, 1000 clips", 30)
            await openIsland()
            for place in MainView.Place.allCases {
                container.openMain(place)
                await pause(3)
                await measure("page \(place.rawValue)", place == .system || place == .dashboard ? 30 : 12)
            }
            container.openSettings(.general)
            await pause(3)
            await measure("page Settings", 12)
            await switchPages()
            closeWindow()
            await pause(8)
            await measure("closed window, after all", 60)
            await play()
            print("MEASURE done")
            NSApp.terminate(nil)
        }

        private func play() async {
            container.integrations.music.pretendToPlay(cover: Self.picture(1))
            await pause(5)
            await measure("a song plays, all closed", 20)
            container.island.toggle()
            await pause(3)
            await measure("a song plays, island open", 20)
            container.island.close()
            container.openMain(.music)
            await pause(3)
            await measure("a song plays, page Music and Video", 20)
            closeWindow()
            await pause(3)
        }

        private func openIsland() async {
            container.island.toggle()
            await pause(3)
            await measure("island open", 30)
            container.island.close()
            await pause(3)
            await measure("island opens and closes 20 times", nil) {
                for _ in 0..<20 {
                    self.container.island.toggle()
                    await self.pause(1)
                    self.container.island.close()
                    await self.pause(1)
                }
            }
        }

        private func switchPages() async {
            var times: [Double] = []
            await measure("50 page changes", nil) {
                for index in 0..<50 {
                    let start = CACurrentMediaTime()
                    self.container.openMain(MainView.Place.allCases[index % MainView.Place.allCases.count])
                    await withCheckedContinuation { done in
                        CATransaction.begin()
                        CATransaction.setCompletionBlock { done.resume() }
                        CATransaction.commit()
                    }
                    times.append((CACurrentMediaTime() - start) * 1000)
                    await self.pause(0.4)
                }
            }
            times.sort()
            print("MEASURE page change median \(times[25]) ms, longest \(times[49]) ms")
        }

        /// Made-up clips, so that lists have something to show.
        private func fill() async {
            guard let clipboard = container.storage?.clipboard else { return }
            for index in 0..<1000 {
                let isPicture = index % 20 == 0
                let text = "Sample \(index) " + String(repeating: "word ", count: index % 40)
                let data = isPicture ? Self.picture(index) : Data(text.utf8)
                let clip = NewClip(
                    kind: isPicture ? .image : .text, contentHash: "sample-\(index)", title: text, text: text,
                    thumbnail: isPicture ? data : nil,
                    representations: [
                        ClipRepresentation(
                            itemIndex: 0, type: isPicture ? "public.png" : "public.utf8-plain-text", data: data)
                    ])
                _ = try? await clipboard.store.save(clip)
            }
            await clipboard.reload()
        }

        private static func picture(_ index: Int) -> Data {
            let bitmap = NSBitmapImageRep(
                bitmapDataPlanes: nil, pixelsWide: 480, pixelsHigh: 300, bitsPerSample: 8, samplesPerPixel: 4,
                hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)
            guard let bitmap else { return Data() }
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
            NSColor(hue: Double(index % 100) / 100, saturation: 0.7, brightness: 0.8, alpha: 1).setFill()
            NSRect(x: 0, y: 0, width: 480, height: 300).fill()
            NSGraphicsContext.restoreGraphicsState()
            return bitmap.representation(using: .png, properties: [:]) ?? Data()
        }

        private func measure(_ name: String, _ seconds: Double?, _ work: () async -> Void = {}) async {
            print("MARK begin \(name)|\(Date.now.timeIntervalSince1970)")
            longest = 0
            let old = Usage()
            await work()
            if let seconds { await pause(seconds) }
            let new = Usage()
            let time = old.date.duration(to: new.date) / .seconds(1)
            func rate(_ value: KeyPath<Usage, Double>) -> Double { (new[keyPath: value] - old[keyPath: value]) / time }
            print("MARK end \(name)|\(Date.now.timeIntervalSince1970)")
            print(
                String(
                    format: "MEASURE %@|%.0f s|cpu %.2f %%|wakeups %.1f /s|energy %.1f mW|memory %.1f MB|stall %.0f ms",
                    name, time, rate(\.processor) * 100, rate(\.wakeups), rate(\.energy), new.memory, longest * 1000))
            fflush(stdout)
        }

        private func pause(_ seconds: Double) async { try? await Task.sleep(for: .seconds(seconds)) }

        private func closeWindow() {
            for window in NSApp.windows where window.isVisible && window.styleMask.contains(.titled) { window.close() }
        }

        private func watchMainThread() {
            let activities: CFRunLoopActivity = [.afterWaiting, .beforeWaiting]
            let observer = CFRunLoopObserverCreateWithHandler(nil, activities.rawValue, true, 0) { _, activity in
                MainActor.assumeIsolated {
                    let now = CACurrentMediaTime()
                    if activity == .beforeWaiting {
                        self.longest = max(self.longest, now - self.wokeAt)
                    } else {
                        self.wokeAt = now
                    }
                }
            }
            CFRunLoopAddObserver(CFRunLoopGetMain(), observer, .commonModes)
        }

        private static func sinceLaunch() -> Double {
            var (info, size) = (kinfo_proc(), MemoryLayout<kinfo_proc>.stride)
            var name = [CTL_KERN, KERN_PROC, KERN_PROC_PID, getpid()]
            guard sysctl(&name, 4, &info, &size, nil, 0) == 0 else { return -1 }
            let start = info.kp_proc.p_un.__p_starttime
            return Date.now.timeIntervalSince1970 - Double(start.tv_sec) - Double(start.tv_usec) / 1e6
        }
    }
#endif
