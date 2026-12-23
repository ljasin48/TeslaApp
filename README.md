# TeslaOne

iPhone app and large Home Screen widget for two Tesla vehicles and home solar. Tesla’s own widgets show one product at a time. TeslaOne puts the whole set on one large widget and one dashboard.

This project lives in the TeslaApp repository.

Until Tesla sign-in succeeds, the app shows a sign-in landing page. The widget shows labeled sample data for two cars and solar.

## Open in Xcode

1. Open `TeslaOne.xcodeproj` on a Mac with Xcode 27.
2. Select the **TeslaOne** target, set your Team, and confirm App Group `group.com.ljasin.TeslaOne` on both the app and the widget.
3. Run on an iPhone or the iPhone Duo simulator.
4. On the Home Screen, add **TeslaOne** and choose Large. On iOS 27 you can also use extra-large portrait.

## Live Tesla data

1. Create a Fleet API app at [developer.tesla.com](https://developer.tesla.com/). Use **Authorization Code and Machine-to-Machine**.
2. Set **Allowed Origin URL(s)** to `https://ljasin48.github.io`. TeslaOne hosts its public key at:

   `https://ljasin48.github.io/.well-known/appspecific/com.tesla.3p.public-key.pem`

3. Add TeslaOne’s redirect URI to **Allowed Redirect URI(s)**:

   `http://localhost:8742/teslaone/oauth/callback`

   Leave `https://my.home-assistant.io/redirect/oauth` in place if Home Assistant still uses this developer app.
4. Enable Vehicle Information, Vehicle Location, Vehicle Commands, Vehicle Charging Management, Energy Product Information, Energy Product Settings, Profile Information, and the refresh-token / offline access scope if the portal lists them.
5. Open TeslaOne, tap **Sign in with Tesla**, and approve access on Tesla’s page. If TeslaOne was already signed in before commands were added, sign out and sign in again so the new scopes are granted.
6. Open a car, tap **Add TeslaOne key**, and approve the key in the Tesla app. Commands need that virtual key on the car.
7. Pull down on the dashboard to refresh.
8. Tap **Edit** on the dashboard to hide products or drag cards into a new order. The same layout is used on the Home Screen widget.

TeslaOne opens Tesla’s login page, intercepts the localhost callback, exchanges the code, stores the access and refresh tokens in the Keychain, and refreshes the access token automatically. The widget reads the last snapshot the app saved. Refreshing the widget does not wake a sleeping car. Tesla’s personal developer credit is $10 a month; streaming and cached reads are the cheap path, and waking cars is the expensive one.

The public key Tesla downloads during partner registration is:

```
-----BEGIN PUBLIC KEY-----
MFkwEwYHKoZIzj0CAQYIKoZIzj0DAQcDQgAEM8vomDX2+TjjauIXayXz9ASIuFBE
xbRLk8LdpfJ+CvVDidzaMrTvAq93aMHwaxBmuX09s8FKAh385NqvdqVebA==
-----END PUBLIC KEY-----
```

In the app, the landing page prompts for **Sign in with Tesla** when the account is signed out.

Vehicle commands such as lock, climate, charging, and sentry are on the car page. Energy commands such as backup reserve, operation mode, and Storm Watch are on the solar page. Tesla requires signed vehicle commands, so TeslaOne signs those requests with its private key after the virtual key is added to the car.

Each car card shows battery, range, location, and mileage. The battery bar is red from 0–10%, yellow from 10–20%, and green above 20%. Location comes from Tesla’s vehicle data and is reverse-geocoded on the phone. Mileage is the car’s odometer.

Car cards use Tesla’s reported paint color when it is available. Settings can override a car to gray, white, black, silver, red, or blue. Vehicle cards use a car icon; solar cards use a house icon.

## Install on a device

This repository does not include signing certificates. On a Mac:

```bash
xcodebuild -project TeslaOne.xcodeproj -scheme TeslaOne -destination 'generic/platform=iOS' -allowProvisioningUpdates
```

Then install from Xcode onto the paired iPhone Duo.
