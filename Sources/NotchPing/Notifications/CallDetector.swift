import AppKit
import CoreAudio
import CoreMediaIO
import NotchPingCore

/// Detects whether you are on a call: some app is capturing the microphone (or the camera).
/// It is what lights the orange/green dot in macOS. Needs no permissions.
@MainActor
final class CallDetector {
    /// (on a call, names of the apps using the mic)
    var onChange: ((Bool, [String]) -> Void)?

    private var timer: Timer?
    private var active = false
    private var offTask: Task<Void, Never>?

    /// Processes that use the mic but are not a call.
    private static let ignored: Set<String> = [
        "com.apple.corespeechd", "com.apple.CoreSpeech", "com.apple.assistant_service", "com.apple.siri",
        "com.apple.VoiceMemos", "com.apple.speech.recognition",
    ]

    func start() {
        timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.poll() }
        }
        timer?.tolerance = 0.5  // lets the system coalesce this wake-up with others
        poll()
    }

    private func poll() {
        let apps = Self.micApps().filter { !Self.ignored.contains($0) && !AppIdentity.all.contains($0) }
        let camera = Self.cameraRunning()
        let names = apps.map { AppInfo.familyName(for: $0) }

        if !apps.isEmpty || camera {
            offTask?.cancel()
            offTask = nil
            active = true
            onChange?(true, names.isEmpty ? [String(localized: "camera")] : names)
        } else if active, offTask == nil {
            // the mic flickers between pauses: wait a bit before considering the call over
            offTask = Task { [weak self] in
                try? await Task.sleep(for: .seconds(5))
                guard !Task.isCancelled, let self else { return }
                self.active = false
                self.offTask = nil
                self.onChange?(false, [])
            }
        }
    }

    // MARK: CoreAudio: processes capturing input

    private static func micApps() -> [String] {
        let system = AudioObjectID(kAudioObjectSystemObject)
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyProcessObjectList,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(system, &addr, 0, nil, &size) == noErr, size > 0 else { return [] }
        var ids = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(system, &addr, 0, nil, &size, &ids) == noErr else { return [] }

        var result: [String] = []
        for id in ids {
            var running: UInt32 = 0
            var runSize = UInt32(MemoryLayout<UInt32>.size)
            var runAddr = AudioObjectPropertyAddress(
                mSelector: kAudioProcessPropertyIsRunningInput,
                mScope: kAudioObjectPropertyScopeGlobal,
                mElement: kAudioObjectPropertyElementMain)
            guard AudioObjectGetPropertyData(id, &runAddr, 0, nil, &runSize, &running) == noErr, running != 0 else { continue }

            var bundle: Unmanaged<CFString>?
            var bundleSize = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
            var bundleAddr = AudioObjectPropertyAddress(
                mSelector: kAudioProcessPropertyBundleID,
                mScope: kAudioObjectPropertyScopeGlobal,
                mElement: kAudioObjectPropertyElementMain)
            if AudioObjectGetPropertyData(id, &bundleAddr, 0, nil, &bundleSize, &bundle) == noErr,
                let name = bundle?.takeRetainedValue() as String?, !name.isEmpty
            {
                result.append(name)
            } else {
                result.append("proceso-\(id)")
            }
        }
        return result
    }

    // MARK: CoreMediaIO: camera in use

    private static func cameraRunning() -> Bool {
        let system = CMIOObjectID(kCMIOObjectSystemObject)
        var addr = CMIOObjectPropertyAddress(
            mSelector: CMIOObjectPropertySelector(kCMIOHardwarePropertyDevices),
            mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeGlobal),
            mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementMain))
        var size: UInt32 = 0
        guard CMIOObjectGetPropertyDataSize(system, &addr, 0, nil, &size) == 0, size > 0 else { return false }
        var ids = [CMIODeviceID](repeating: 0, count: Int(size) / MemoryLayout<CMIODeviceID>.size)
        var used: UInt32 = 0
        guard CMIOObjectGetPropertyData(system, &addr, 0, nil, size, &used, &ids) == 0 else { return false }

        for id in ids {
            var running: UInt32 = 0
            var runAddr = CMIOObjectPropertyAddress(
                mSelector: CMIOObjectPropertySelector(kCMIODevicePropertyDeviceIsRunningSomewhere),
                mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeGlobal),
                mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementMain))
            var got: UInt32 = 0
            if CMIOObjectGetPropertyData(id, &runAddr, 0, nil, UInt32(MemoryLayout<UInt32>.size), &got, &running) == 0, running != 0 {
                return true
            }
        }
        return false
    }
}
