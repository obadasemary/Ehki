import CoreAudio
import CryptoKit
import Foundation

struct AudioError: LocalizedError {
    let call: String
    let status: OSStatus
    var errorDescription: String? { "\(call): \(status)" }
}

func check(_ status: OSStatus, _ call: String) throws {
    guard status == noErr else { throw AudioError(call: call, status: status) }
}

enum Hardware {
    static let system = AudioObjectID(kAudioObjectSystemObject)

    static func address(
        _ selector: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal
    ) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }

    static func number(
        _ object: AudioObjectID, _ selector: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal
    ) -> UInt32? {
        var address = address(selector, scope)
        var value: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        guard AudioObjectHasProperty(object, &address), AudioObjectGetPropertyData(object, &address, 0, nil, &size, &value) == noErr else {
            return nil
        }
        return value
    }

    static func text(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector) -> String? {
        var address = address(selector)
        var value: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(object, &address, 0, nil, &size, &value) == noErr else { return nil }
        return value?.takeRetainedValue() as String?
    }

    static func objects(_ selector: AudioObjectPropertySelector) -> [AudioObjectID] {
        var address = address(selector)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(system, &address, 0, nil, &size) == noErr, size > 0 else { return [] }
        var found = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(system, &address, 0, nil, &size, &found) == noErr else { return [] }
        return Array(found.prefix(Int(size) / MemoryLayout<AudioObjectID>.size))
    }

    static func code(_ value: UInt32) -> String {
        String(bytes: [24, 16, 8, 0].map { UInt8(truncatingIfNeeded: value >> $0) }, encoding: .ascii) ?? String(value)
    }

    static func hidden(_ id: String) -> String {
        SHA256.hash(data: Data(id.utf8)).prefix(6).map { String(format: "%02x", $0) }.joined()
    }
}

struct AudioProcess {
    let object: AudioObjectID
    let pid: Int32
    let bundle: String
    let playing: Bool
    let listening: Bool

    static func all() -> [AudioProcess] {
        Hardware.objects(kAudioHardwarePropertyProcessObjectList).compactMap { object in
            guard let pid = Hardware.number(object, kAudioProcessPropertyPID) else { return nil }
            return AudioProcess(
                object: object, pid: Int32(bitPattern: pid), bundle: Hardware.text(object, kAudioProcessPropertyBundleID) ?? "",
                playing: Hardware.number(object, kAudioProcessPropertyIsRunningOutput) == 1,
                listening: Hardware.number(object, kAudioProcessPropertyIsRunningInput) == 1
            )
        }
    }
}

enum OutputRoute {
    private static let phones = #"airpods|earpods|beats|\bbose\b.*\bqc|quietcomfort|\bw[hf]-|headset|headphone|earbud|\bbuds|earphone"#
    private static let speakers = #"speak|\bpill\b|soundlink|soundbar|homepod|sonos"#

    static func current() -> (headphones: Bool, kind: String)? {
        guard let device = Hardware.number(Hardware.system, kAudioHardwarePropertyDefaultOutputDevice), device != kAudioObjectUnknown else {
            return nil
        }
        let transport = Hardware.number(device, kAudioDevicePropertyTransportType) ?? 0
        return (
            isHeadphones(
                name: Hardware.text(device, kAudioObjectPropertyName) ?? "", uid: Hardware.text(device, kAudioDevicePropertyDeviceUID) ?? "",
                transport: transport, source: Hardware.number(device, kAudioDevicePropertyDataSource, kAudioObjectPropertyScopeOutput)
            ),
            Hardware.code(transport)
        )
    }

    static func isHeadphones(name: String, uid: String, transport: UInt32, source: UInt32?) -> Bool {
        switch transport {
        case kAudioDeviceTransportTypeBuiltIn:
            source == 0x6864_706E || uid.localizedCaseInsensitiveContains("headphone") || name.localizedCaseInsensitiveContains("headphone")
        case kAudioDeviceTransportTypeBluetooth, kAudioDeviceTransportTypeBluetoothLE, kAudioDeviceTransportTypeUSB:
            matches(phones, name) && !matches(speakers, name)
        default: false
        }
    }

    private static func matches(_ pattern: String, _ name: String) -> Bool {
        name.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil
    }
}
