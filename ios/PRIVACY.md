# Coordinate Lab Privacy Policy

Effective date: August 3, 2026

Coordinate Lab does not create user accounts and does not operate its own account, analytics, telemetry, or location server. The app uses Google AdMob to display a banner advertisement.

The Google Mobile Ads SDK may process information needed to request, deliver, secure, measure, and report ads, such as IP address, device and app information, diagnostic information, and interactions with advertisements. Google's handling of this information is governed by Google's privacy policy and advertising terms. Coordinate Lab requests non-personalized advertising and disables the Google publisher first-party identifier in the SDK. The app does not request App Tracking Transparency permission and does not directly access the advertising identifier.

Where required, Google's User Messaging Platform asks for the user's advertising privacy choice before ads are requested. When Google reports that privacy options must remain available, the app shows an **廣告隱私設定** button so the choice can be reviewed or changed. If consent information cannot be obtained and Google does not indicate that ads may be requested, no ad request is made.

Place queries and route requests are processed through Apple's MapKit and Apple Maps services. Their processing is governed by Apple's privacy policy and the user's Apple service settings. Coordinate Lab does not separately transmit these queries to the developer.

Selected places, route progress, speed settings, and cooldown reminders are used on the device for the current simulation. While a simulation is active, the app requests physical-location permission so iOS can keep the simulation connection available in the background. Physical-location updates are ignored and are not stored or sent to the developer. Background location updates stop when the simulation stops and are not automatically restored when the app launches again. If the user explicitly chooses “use my current location” as a route origin while no simulation is active, the app performs one physical-location lookup for that selection. The user-selected simulated coordinate is sent only through the local LocalDevVPN route to Apple's developer location-simulation service on the paired iPhone. Location permission can be changed at any time in iOS Settings.

The app reads a device-specific pairing file placed by the user's desktop iLoader utility. This file can contain sensitive device pairing credentials. Coordinate Lab validates the file locally, stores its working copy with iOS file protection, excludes it from device backups, and does not upload it to the developer. Users must not share pairing files between devices or with other people.

If the user allows notifications, Coordinate Lab sends a local notification when a route preview finishes. Notification permission can be changed at any time in iOS Settings.

Privacy questions may be submitted through the private support channel listed on the app's App Store product page. Do not send Apple IDs, device logs, certificates, or other sensitive data with a support request.

Google privacy information: https://policies.google.com/privacy

How Google uses information from sites or apps that use its services: https://policies.google.com/technologies/partner-sites
