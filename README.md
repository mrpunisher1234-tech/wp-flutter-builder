# WP to Flutter - Cloud Build Engine 🚀

Automated cloud compiler service for the WP to Flutter WordPress plugin.

Every build request is guarded by a license key, compiled on GitHub's Linux
runners (Flutter stable + Java 17 + Temurin), and published as a GitHub
Release with both installable formats:

- **APK** (`app-release.apk`) — direct installation for testing on a phone.
- **AAB** (`app-release.aab`) — Android App Bundle for Google Play, Cafe Bazaar
  and Myket publishing.

The Android platform folder (`android/`) is **never committed** — the pipeline
generates fresh, always-up-to-date Gradle scaffolding on the runner with
`flutter create --platforms=android .` before compiling.

## 📱 Recent Applications Built

| نام وب‌سایت / اپلیکیشن | تاریخ ساخت | نسخه نصبی تستی (APK) | نسخه انتشار مارکت‌ها (AAB) |
| :--- | :--- | :--- | :--- |
| گجتال | 2026-10-30 16:32 UTC | [Download APK](https://github.com/mrpunisher1234-tech/wp-flutter-builder/releases/download/build-2/app-release.apk) | — |
| گجتال | 2026-10-30 17:12 UTC | — | [Download AAB](https://github.com/mrpunisher1234-tech/wp-flutter-builder/releases/download/build-3/app-release.aab) |
| گجتال | 2026-10-30 19:00 UTC | [Download APK](https://github.com/mrpunisher1234-tech/wp-flutter-builder/releases/download/build-4/app-release.apk) | — |
| گجتال | 2026-10-30 19:33 UTC | [Download APK](https://github.com/mrpunisher1234-tech/wp-flutter-builder/releases/download/build-6/app-release.apk) | — |
| گجتال | 2026-10-30 20:10 UTC | [Download APK](https://github.com/mrpunisher1234-tech/wp-flutter-builder/releases/download/build-9/app-release.apk) | — |
| گجتال | 2026-10-30 20:48 UTC | [Download APK](https://github.com/mrpunisher1234-tech/wp-flutter-builder/releases/download/build-11/app-release.apk) | — |
| گجتال | 2026-10-30 21:33 UTC | [Download APK](https://github.com/mrpunisher1234-tech/wp-flutter-builder/releases/download/build-12/app-release.apk) | — |
| گجتال | 2026-10-30 23:12 UTC | [Download APK](https://github.com/mrpunisher1234-tech/wp-flutter-builder/releases/download/build-13/app-release.apk) | — |
| گجتال | 2026-10-30 23:29 UTC | [Download APK](https://github.com/mrpunisher1234-tech/wp-flutter-builder/releases/download/build-14/app-release.apk) | — |
| گجتال | 2026-10-31 09:03 UTC | [Download APK](https://github.com/mrpunisher1234-tech/wp-flutter-builder/releases/download/build-15/app-release.apk) | — |
# WP to Flutter - Build Showcase

| App | Built | APK | AAB |
| --- | --- | --- | --- |
| گجتال | 2026-11-23 23:48 UTC | [Download APK](https://github.com/mrpunisher1234-tech/wp-flutter-builder/releases/download/build-50/app-release.apk) | [Download AAB](https://github.com/mrpunisher1234-tech/wp-flutter-builder/releases/download/build-50/app-release.aab) |
| گجتال | 2026-11-23 23:56 UTC | [Download APK](https://github.com/mrpunisher1234-tech/wp-flutter-builder/releases/download/build-51/app-release.apk) | [Download AAB](https://github.com/mrpunisher1234-tech/wp-flutter-builder/releases/download/build-51/app-release.aab) |
| گجتال | 2026-11-24 00:20 UTC | [Download APK](https://github.com/mrpunisher1234-tech/wp-flutter-builder/releases/download/build-52/app-release.apk) | [Download AAB](https://github.com/mrpunisher1234-tech/wp-flutter-builder/releases/download/build-52/app-release.aab) |
| گجتال | 2026-11-24 00:56 UTC | [Download APK](https://github.com/mrpunisher1234-tech/wp-flutter-builder/releases/download/build-53/app-release.apk) | [Download AAB](https://github.com/mrpunisher1234-tech/wp-flutter-builder/releases/download/build-53/app-release.aab) |
| گجتال | 2026-11-24 01:10 UTC | [Download APK](https://github.com/mrpunisher1234-tech/wp-flutter-builder/releases/download/build-54/app-release.apk) | [Download AAB](https://github.com/mrpunisher1234-tech/wp-flutter-builder/releases/download/build-54/app-release.aab) |
| گجتال | 2026-11-24 01:26 UTC | [Download APK](https://github.com/mrpunisher1234-tech/wp-flutter-builder/releases/download/build-55/app-release.apk) | [Download AAB](https://github.com/mrpunisher1234-tech/wp-flutter-builder/releases/download/build-55/app-release.aab) |
| گجتال | 2026-11-24 01:43 UTC | [Download APK](https://github.com/mrpunisher1234-tech/wp-flutter-builder/releases/download/build-57/app-release.apk) | [Download AAB](https://github.com/mrpunisher1234-tech/wp-flutter-builder/releases/download/build-57/app-release.aab) |
| گجتال | 2026-11-24 01:57 UTC | [Download APK](https://github.com/mrpunisher1234-tech/wp-flutter-builder/releases/download/build-60/app-release.apk) | [Download AAB](https://github.com/mrpunisher1234-tech/wp-flutter-builder/releases/download/build-60/app-release.aab) |
| گجتال | 2026-11-24 02:05 UTC | [Download APK](https://github.com/mrpunisher1234-tech/wp-flutter-builder/releases/download/build-61/app-release.apk) | [Download AAB](https://github.com/mrpunisher1234-tech/wp-flutter-builder/releases/download/build-61/app-release.aab) |
| گجتال | 2026-11-24 02:16 UTC | [Download APK](https://github.com/mrpunisher1234-tech/wp-flutter-builder/releases/download/build-62/app-release.apk) | [Download AAB](https://github.com/mrpunisher1234-tech/wp-flutter-builder/releases/download/build-62/app-release.aab) |
| گجتال | 2026-11-24 02:27 UTC | [Download APK](https://github.com/mrpunisher1234-tech/wp-flutter-builder/releases/download/build-69/app-release.apk) | [Download AAB](https://github.com/mrpunisher1234-tech/wp-flutter-builder/releases/download/build-69/app-release.aab) |
| گجتال | 2026-11-24 02:33 UTC | [Download APK](https://github.com/mrpunisher1234-tech/wp-flutter-builder/releases/download/build-70/app-release.apk) | [Download AAB](https://github.com/mrpunisher1234-tech/wp-flutter-builder/releases/download/build-70/app-release.aab) |
| گجتال | 2026-11-28 08:56 UTC | [Download APK](https://github.com/mrpunisher1234-tech/wp-flutter-builder/releases/download/build-71/app-release.apk) | [Download AAB](https://github.com/mrpunisher1234-tech/wp-flutter-builder/releases/download/build-71/app-release.aab) |
| گجتال | 2026-11-29 21:02 UTC | [Download APK](https://github.com/mrpunisher1234-tech/wp-flutter-builder/releases/download/build-72/app-release.apk) | [Download AAB](https://github.com/mrpunisher1234-tech/wp-flutter-builder/releases/download/build-72/app-release.aab) |
| گجتال | 2026-11-29 21:30 UTC | [Download APK](https://github.com/mrpunisher1234-tech/wp-flutter-builder/releases/download/build-73/app-release.apk) | [Download AAB](https://github.com/mrpunisher1234-tech/wp-flutter-builder/releases/download/build-73/app-release.aab) |
| گجتال | 2026-11-29 22:07 UTC | [Download APK](https://github.com/mrpunisher1234-tech/wp-flutter-builder/releases/download/build-74/app-release.apk) | [Download AAB](https://github.com/mrpunisher1234-tech/wp-flutter-builder/releases/download/build-74/app-release.aab) |
| گجتال | 2026-11-29 22:35 UTC | [Download APK](https://github.com/mrpunisher1234-tech/wp-flutter-builder/releases/download/build-75/app-release.apk) | [Download AAB](https://github.com/mrpunisher1234-tech/wp-flutter-builder/releases/download/build-75/app-release.aab) |
| گجتال | 2026-11-29 22:50 UTC | [Download APK](https://github.com/mrpunisher1234-tech/wp-flutter-builder/releases/download/build-76/app-release.apk) | [Download AAB](https://github.com/mrpunisher1234-tech/wp-flutter-builder/releases/download/build-76/app-release.aab) |
| گجتال | 2026-11-29 23:08 UTC | [Download APK](https://github.com/mrpunisher1234-tech/wp-flutter-builder/releases/download/build-77/app-release.apk) | [Download AAB](https://github.com/mrpunisher1234-tech/wp-flutter-builder/releases/download/build-77/app-release.aab) |
| گجتال | 2026-11-29 23:20 UTC | [Download APK](https://github.com/mrpunisher1234-tech/wp-flutter-builder/releases/download/build-78/app-release.apk) | [Download AAB](https://github.com/mrpunisher1234-tech/wp-flutter-builder/releases/download/build-78/app-release.aab) |
| گجتال | 2026-11-29 23:30 UTC | [Download APK](https://github.com/mrpunisher1234-tech/wp-flutter-builder/releases/download/build-79/app-release.apk) | [Download AAB](https://github.com/mrpunisher1234-tech/wp-flutter-builder/releases/download/build-79/app-release.aab) |
| گجتال | 2026-11-30 00:43 UTC | [Download APK](https://github.com/mrpunisher1234-tech/wp-flutter-builder/releases/download/build-80/app-release.apk) | [Download AAB](https://github.com/mrpunisher1234-tech/wp-flutter-builder/releases/download/build-80/app-release.aab) |
| گجتال | 2026-11-30 00:58 UTC | [Download APK](https://github.com/mrpunisher1234-tech/wp-flutter-builder/releases/download/build-81/app-release.apk) | [Download AAB](https://github.com/mrpunisher1234-tech/wp-flutter-builder/releases/download/build-81/app-release.aab) |
| گجتال | 2026-11-30 01:08 UTC | [Download APK](https://github.com/mrpunisher1234-tech/wp-flutter-builder/releases/download/build-82/app-release.apk) | [Download AAB](https://github.com/mrpunisher1234-tech/wp-flutter-builder/releases/download/build-82/app-release.aab) |
| گجتال | 2026-11-30 01:20 UTC | [Download APK](https://github.com/mrpunisher1234-tech/wp-flutter-builder/releases/download/build-85/app-release.apk) | [Download AAB](https://github.com/mrpunisher1234-tech/wp-flutter-builder/releases/download/build-85/app-release.aab) |
| گجتال | 2026-11-30 01:54 UTC | [Download APK](https://github.com/mrpunisher1234-tech/wp-flutter-builder/releases/download/build-86/app-release.apk) | [Download AAB](https://github.com/mrpunisher1234-tech/wp-flutter-builder/releases/download/build-86/app-release.aab) |
| گجتال | 2026-11-30 08:18 UTC | [Download APK](https://github.com/mrpunisher1234-tech/wp-flutter-builder/releases/download/build-87/app-release.apk) | [Download AAB](https://github.com/mrpunisher1234-tech/wp-flutter-builder/releases/download/build-87/app-release.aab) |
| گجتال | 2026-11-30 11:32 UTC | [Download APK](https://github.com/mrpunisher1234-tech/wp-flutter-builder/releases/download/build-88/app-release.apk) | [Download AAB](https://github.com/mrpunisher1234-tech/wp-flutter-builder/releases/download/build-88/app-release.aab) |
