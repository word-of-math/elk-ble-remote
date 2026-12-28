# ELK Remote for iPhone

A native remote for LED lights that use the ELK Bluetooth protocol: the ones made for Lotus Lantern, Magic Lantern and similar apps. It's written in Swift with SwiftUI and CoreBluetooth, has no dependencies, and needs iOS 17 or later.

## Get the app file

Every change is tested and built on GitHub's Macs. The newest build that passed is on the draft release called **iPhone app** (Releases, visible only to people with access to this repository). `ELKRemote.ipa` isn't signed, so an iPhone won't take it as it is. Something has to sign it with an Apple Account first:

- **Free Apple Account, from Windows or a Mac:** install it with [Sideloadly](https://sideloadly.io). Apple lets apps signed this way run for 7 days, and Sideloadly can renew them by itself while the computer and iPhone are on the same Wi-Fi.
- **Apple Developer Program (paid, yearly):** sign it with your team and share it through TestFlight.

With a Mac you can also open `ELKRemote.xcodeproj`, pick your team under Signing & Capabilities, and press Run.

## How it's organized

| Folder | What's in it |
| --- | --- |
| `ELKRemote/Core` | What the lights understand (`CommandSet`), one light (`Light`), and all of them together (`Remote`). No screens, no Bluetooth. |
| `ELKRemote/Bluetooth` | Finding, connecting and writing (`BluetoothRadio`), sending no faster than a light can take (`Outbox`), and pretend lights for tests (`SimulatedRadio`). |
| `ELKRemote/Screens` | SwiftUI. |
| `ELKRemoteTests` | Every message checked against a reference table, and the whole app run with pretend lights. |
| `ELKRemoteUITests` | Taps through every screen, takes pictures, and runs Apple's accessibility check. |

The iPhone simulator has no Bluetooth. Start the app with `-simulatedLights` there to get pretend lights, and add `-added` to have three of them set up already.

## Adding a model

`CommandSet.all` lists every known model and only says what each does differently from its family. Add a line there, and add the model to `reference.json` in the tests.

## Credits

The bytes were worked out by [elkbledom](https://github.com/dave-code-ruiz/elkbledom) (MIT) and [uantii-hex-ble](https://github.com/rnodern/uantii-hex-ble).
