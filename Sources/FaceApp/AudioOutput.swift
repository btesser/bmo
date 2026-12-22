import CoreAudio
import Foundation

struct AudioOutput {
    let uid: String
    let name: String

    static var selectedUID: String? {
        get { UserDefaults.standard.string(forKey:"AudioOutputUID") }
        set { UserDefaults.standard.set(newValue, forKey:"AudioOutputUID") }
    }

    static func available() -> [AudioOutput] {
        let hardware = AudioObjectID(kAudioObjectSystemObject)
        let ids = objects(hardware, kAudioHardwarePropertyDevices)
        return ids.compactMap { id in
            guard !objects(id, kAudioDevicePropertyStreams, kAudioDevicePropertyScopeOutput).isEmpty,
                  let uid = string(id, kAudioDevicePropertyDeviceUID),
                  let name = string(id, kAudioObjectPropertyName) else { return nil }
            return AudioOutput(uid:uid, name:name)
        }
    }

    private static func objects(_ id: AudioObjectID, _ selector: AudioObjectPropertySelector,
                                _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> [AudioObjectID] {
        var address = AudioObjectPropertyAddress(mSelector:selector, mScope:scope, mElement:kAudioObjectPropertyElementMain)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(id, &address, 0, nil, &size) == noErr, size > 0 else { return [] }
        var ids = [AudioObjectID](repeating:0, count:Int(size)/MemoryLayout<AudioObjectID>.stride)
        guard AudioObjectGetPropertyData(id, &address, 0, nil, &size, &ids) == noErr else { return [] }
        return ids
    }

    private static func string(_ id: AudioObjectID, _ selector: AudioObjectPropertySelector) -> String? {
        var address = AudioObjectPropertyAddress(mSelector:selector, mScope:kAudioObjectPropertyScopeGlobal,
                                                 mElement:kAudioObjectPropertyElementMain)
        var result: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout.size(ofValue:result))
        guard AudioObjectGetPropertyData(id, &address, 0, nil, &size, &result) == noErr,
              let value = result?.takeRetainedValue() else { return nil }
        return value as String
    }
}
