# LE Audio probe for macOS

Diagnostic for the private LE Audio surface in CoreBluetooth on macOS 27.

## Run

```
./build.sh
./build/le-audio-probe
```

## What it shows

The probe prints the private LE Audio methods on `CBCentralManager`, `CBPeripheral` and
`CBLEAudioSessionInfo`, then tries to create the LE Audio XPC connection and reports
whether `bluetoothaudiod` is reachable.

## Findings on macOS 27.2.1, MacBookPro18,3

1. The controller is capable. `system_profiler SPBluetoothDataType` reports
   `Chipset: BCM_4387` and `Supported services: ... LEA ...`, so the firmware advertises
   LE Audio.

2. `bluetoothd` contains a full LE Audio stack: CIG and CIS setup, ISO data paths,
   LC3, presets, volume and microphone control. Strings include
   `CBMsgIdSetupCIG`, `CBMsgIdConnectCIS`, `CBMsgIdLEAudioRegister`,
   `Activating Input ISO Stream for CIG ID`, and `LE_CIS_RECORD`.

3. CoreBluetooth exposes a private client API:
   `registerLEAudioClient`, `startLEAudioXPC`, `createXPCForLEAudio`, `audioSessions`,
   `changeVolumeForSession:withVolume:withResponse:`,
   `setMicrophoneMuteStateForSession:withMicMuteState:withResponse:`, and on
   `CBPeripheral` `sendLEAudioMsg:args:completion:`, `readPresets:`,
   `setActivePreset:OptionalPresetIndex:withResponse:`.

4. The API is dormant without an LE Audio device. `createXPCForLEAudio` connects to
   `com.apple.bluetoothaudiod.leaudio-extension`. `bluetoothaudiod` is an on-demand
   LaunchAgent (`/System/Library/LaunchAgents/com.apple.bluetoothaudiod.plist`) that
   stays in `state = not running` until an LE Audio device connects. With no device,
   `_leAudioXpcConnection` stays nil and `registerLEAudioClient` traps with
   `_xpc_api_misuse` (SIGTRAP).

5. Raw HCI is closed. `BluetoothHCISetupUserClient` returns `kIOReturnUnsupported`
   (0xE00002C7) even as root. The kext declares
   `UsbUserClientEntitlementRequired = com.apple.bluetooth.control`, an Apple-private
   entitlement. The 2018 InternalBlue technique no longer works without patching the
   kext with SIP disabled.

## Conclusion

The software exists and the controller supports it, but the path is gated by the
presence of an LE Audio device. There is no software-only way to bring LE Audio up on
this Mac. The probe is the safe client skeleton: it will exercise the real path once an
LE Audio device is connected.
