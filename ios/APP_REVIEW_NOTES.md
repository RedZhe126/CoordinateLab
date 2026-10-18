# App Review Notes

Coordinate Lab is a developer-oriented iPhone location-simulation utility. The submission depends on a separate LocalDevVPN app and a per-device pairing file placed through the desktop iLoader utility. These requirements are disclosed here because they are necessary to exercise the core feature.

- Place search and routes use MapKit and Apple Maps.
- Single-point mode sends the selected coordinate to Apple's developer location-simulation service on the paired iPhone.
- Two-point mode requests an Apple Maps driving route and sends coordinates along that route at the selected speed.
- The app uses Network.framework to reach `10.7.0.1:49152` through LocalDevVPN. It does not include a VPN extension or create VPN configurations itself.
- The device pairing file is produced by iLoader on a trusted Mac, copied into the app's Documents directory, validated as a plist, then stored locally with iOS file protection and excluded from backup.
- The device protocol client is built from the MIT-licensed `j-kcoxson/idevice` source. It communicates with Apple developer services over the local tunnel and does not link against private Apple frameworks.
- Developer Mode and compatible mounted developer services may be required on the test device.
- The app includes Google Mobile Ads SDK solely for a compact banner fixed at the bottom of the main screen. It does not download executable code or use private frameworks.
- Advertising requests are non-personalized, and the Google publisher first-party identifier is disabled in the SDK.
- Google's User Messaging Platform is checked at each launch. Ads are requested only when its `canRequestAds` state permits it; a privacy-options button is shown whenever UMP requires one.
- Debug builds use Google's official test banner ID. App Store Release builds use the production banner ID.
- Notification permission is optional and is used only for a local route-completion notification.
- Location permission is requested when a simulation starts. Background location mode keeps the local developer-service connection active while the app is not visible; physical GPS coordinates are not stored or sent to the developer. The blue iOS background-location indicator remains visible, and stopping the simulation stops background location updates.

The interface is in Traditional Chinese. To review the core feature, a prepared iPhone with LocalDevVPN connected and its own iLoader pairing file is required. In single-point mode, tap the map or search for a place and then tap **模擬此位置**. For two-point mode, choose a start and destination, tap **尋找路線**, then **開始模擬**. Speed can be adjusted from 1–100 km/h while running. Pause retains the current simulated position, resume continues from that position, and Stop clears the simulated location.
