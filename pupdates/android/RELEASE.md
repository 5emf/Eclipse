# Eclipse for Android

Eclipse updates Pupdates in place through Settings → Check for updates. The package ID remains `com.pupdates.app`. Keep the release signing key and the existing `Pupdates.apk` and `pupdates-android.json` download names.

This release adds the solar eclipse icon, the Kingdom Hearts menu default, owner sign-in at startup and the built-in management panel. Personal trade history and player reporting stay in-game.

Before installing, verify the control service returns both `mobileOwner` and `auraOwner` as true for the signed-in owner. Earlier server versions cannot unlock the app. See [service setup](../../trading/README.md).
