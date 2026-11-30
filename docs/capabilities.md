# Capabilities

Each platform declares what it could support in principle and whether this
build implements it (`sf_core/lib/src/capabilities.dart`). The app shows both
under Tools → Capability registry.

In the current release only **local network transfer** and **UDP broadcast
discovery** are marked implemented, and only on Android; everything else is not. The registry
exists so releases cannot over-promise. Summary of potential support:

| Capability | Android | iOS | Windows/macOS | Linux | Web |
| --- | --- | --- | --- | --- | --- |
| Local network transfer | Yes | Yes (permission) | Yes | Yes | Limited (needs native host) |
| mDNS discovery | Yes | Yes | Yes | Yes | No |
| Wi-Fi Direct | Yes | No | Limited | Limited | No |
| Installed app browser | Limited | No | No | No | No |
| APK extraction | Limited | No | No | No | No |
| Background transfer | Limited | Limited | Yes | Yes | Limited |
| Host web portal | Yes | Limited | Yes | Yes | No |

"Limited" means OS restrictions, permissions or caveats apply.
