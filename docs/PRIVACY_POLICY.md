# Privacy Policy for PinPoint

**Effective Date:** December 5, 2026  
**Developer:** Amit (`artizticamit`)  
**App Package ID:** `io.github.artizticamit.pinpoint`

PinPoint is built with a privacy-first, offline-first design. This Privacy Policy explains how PinPoint handles your information.

## 1. Information Stored on Your Device
All core app data you create—including saved GPS coordinates, pin titles, notes, categories, collections, and locally attached photo paths—is stored **exclusively on your device** in a local SQLite database.

- PinPoint **does not** require an account or sign-in.
- PinPoint **does not** include analytics, crash-reporting SDKs, advertising SDKs, or behavioral trackers.
- The developer **does not** operate a backend server and does not collect, view, or sell your saved pins or personal data.

## 2. Location Permissions
PinPoint requests **Precise Location (`ACCESS_FINE_LOCATION`)** and **Approximate Location (`ACCESS_COARSE_LOCATION`)** solely when you use the app in the foreground to:
- Capture your current GPS coordinates and accuracy when saving a pin.
- Show your current position on the map and calculate distances to nearby saved pins.

PinPoint does **not** access your location in the background. You can deny or revoke location permission at any time in Android system settings and still add pins manually on the map or by entering coordinates.

## 3. Map Tiles & Third-Party Services
When you view the online map or download an offline map region, the MapLibre SDK sends standard HTTPS requests to the configured map tile provider (**MapTiler**, unless offline tiles are already cached). Like any web request, this temporarily transmits your device's IP address and the requested map tile coordinates (the geographic area visible on screen) to MapTiler so map tiles can be delivered.

- MapTiler Privacy Policy: https://www.maptiler.com/privacy-policy/

If you tap **Navigate** on a pin and choose an external maps application (such as Google Maps, Apple Maps, or OpenStreetMap), PinPoint hands those coordinates to the external app/website you selected, which is governed by that provider's privacy policy.

## 4. Data Export, Backup & Deletion
- You can export your pins as JSON or GeoJSON at any time from **Settings → Backup & Data**. Exported files remain under your control on your device.
- Deleting a pin or uninstalling PinPoint permanently removes its local database records from your device.

## 5. Children's Privacy
PinPoint is a general-purpose utility app and is not directed to children under 13.

## 6. Contact
If you have questions about this Privacy Policy, please contact the developer via the GitHub repository issues page:  
https://github.com/artizticamit/gpspinpoint/issues
