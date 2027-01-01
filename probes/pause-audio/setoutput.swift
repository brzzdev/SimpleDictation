import CoreAudio
import Foundation
var address = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDevices, mScope: kAudioObjectPropertyScopeGlobal, mElement: 0)
var size: UInt32 = 0
AudioObjectGetPropertyDataSize(1, &address, 0, nil, &size)
var ids = [AudioObjectID](repeating: 0, count: Int(size) / 4)
AudioObjectGetPropertyData(1, &address, 0, nil, &size, &ids)
for var id in ids {
  var uidAddress = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyDeviceUID, mScope: kAudioObjectPropertyScopeGlobal, mElement: 0)
  var uid: Unmanaged<CFString>?; var uidSize = UInt32(8)
  AudioObjectGetPropertyData(id, &uidAddress, 0, nil, &uidSize, &uid)
  let name = uid!.takeRetainedValue() as String
  print(id, name)
  guard name.contains(CommandLine.arguments[1]) else { continue }
  var output = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultOutputDevice, mScope: kAudioObjectPropertyScopeGlobal, mElement: 0)
  print("set", AudioObjectSetPropertyData(1, &output, 0, nil, 4, &id))
}
