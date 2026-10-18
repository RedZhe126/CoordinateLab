# Third-Party Notices

Coordinate Lab includes the following Google packages through Swift Package Manager:

- Google Mobile Ads SDK 13.7.0 — https://github.com/googleads/swift-package-manager-google-mobile-ads
- Google User Messaging Platform SDK 3.1.0 — https://github.com/googleads/swift-package-manager-google-user-messaging-platform

The Swift package wrappers are provided under the Apache License 2.0. The downloaded Google binary frameworks and advertising services are governed by Google's applicable SDK and service terms. These components are not relicensed under this project's proprietary license.

Coordinate Lab also includes a static library built locally from `j-kcoxson/idevice` commit `201e2f00c900b5a4858db12eeac0dec042e47117`:

- Source: https://github.com/jkcoxson/idevice
- License: MIT
- Copyright 2026 Jackson Coxson

The MIT copyright and permission notice from that project must remain included with distributions containing this library. The library was built from reviewed source for iPhone arm64; no StikDebug binary or AGPL source is included.

> Copyright 2026 Jackson Coxson
>
> Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the “Software”), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:
>
> The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.
>
> THE SOFTWARE IS PROVIDED “AS IS”, WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.

The application uses SwiftUI, MapKit, Foundation, Core Location value types, and UserNotifications supplied by Apple as part of the iOS SDK. Their use is governed by the applicable Apple developer agreements, not by this project's proprietary license.

Before adding another dependency, record its exact name, version, source URL, license, copyright notice, and redistribution requirements here. GPL, AGPL, SSPL, and unverified binary-only dependencies must not be added to the App Store target.
