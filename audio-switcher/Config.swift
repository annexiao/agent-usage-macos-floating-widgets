// Your devices and the rows of the widget. This is the only file to edit for your own setup.
// Device names must match macOS exactly: `system_profiler SPAudioDataType` lists them.
// Bluetooth addresses: `system_profiler SPBluetoothDataType` (connecting needs `brew install blueutil`).
// The four rows below are an example; AGENT-SETUP.md replaces them with your own.

let headset = Device(name: "USB Headset", label: "Headset", icon: .headset)
let airpods = Device(name: "AirPods Pro", label: "AirPods", icon: .airpods,
                     bluetooth: Bluetooth(address: "aa-bb-cc-dd-ee-01", hint: "Open the case or put them in"))
let speaker = Device(name: "Bluetooth Speaker", label: "Speaker", icon: .speaker,
                     bluetooth: Bluetooth(address: "aa-bb-cc-dd-ee-02", hint: "Turn the speaker on"))
let macSpeakers = Device(name: "MacBook Pro Speakers", label: "MacBook", icon: .mac)
let macMic = Device(name: "MacBook Pro Microphone", label: "MacBook", icon: .mac)

// One row per preset, top to bottom. Four rows fill the widget's square.
let presets = [
    Preset(title: "Headset", output: headset, input: headset,
           oddity: "No sound? Press its power button. It sleeps when idle.", oddityIcon: "power"),
    // AirPods and the speaker use the MacBook's mic. The input column shows that, so there is no note.
    Preset(title: "AirPods", output: airpods, input: macMic),
    Preset(title: "Speaker", output: speaker, input: macMic),
    Preset(title: "MacBook", output: macSpeakers, input: macMic),
]
