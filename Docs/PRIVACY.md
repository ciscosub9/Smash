# Privacy Policy

Smash keeps your badminton data on your device. Smash has no account system of its own, and we do not collect your records.

## Applies to both Android and iOS

- No analytics, no ads, no ad SDK, no crash reporting that sends anything to us, and no tracking.
- No account with Smash. We never receive your name, sessions, scores, expenses, income, notes or backup files.
- Everything you log — play sessions, matches, training, gym sessions, tournaments, players and wallet entries — is stored locally on your device by default.
- Your profile picture is an icon that ships with the app, with a colour you choose. Smash doesn't ask for photo-library access.
- Backups are files you create yourself. If you add a password, the file is encrypted on your device with PBKDF2-SHA256 and AES-GCM. We never see the password or the file.
- Backups use the same format on both apps, so an encrypted backup can be restored by either one.
- Links to GitHub and the app stores open external sites with their own privacy policies.

## iOS only

- Local storage uses SwiftData. Turn on iCloud sync and your records go into **your** iCloud account through CloudKit. Apple's privacy terms cover that storage. Smash has no server of its own and can't read your iCloud contents.
- Your profile and settings — name, skill level, avatar, activity goal, appearance, dashboard view, time format and currency — follow your Storage choice. In local mode they stay on the device. In iCloud mode, when you're signed in, they are mirrored through iCloud key-value storage so they follow you to your other devices.
- **Write an app review** opens Apple's StoreKit sheet. Anything you write goes to Apple, not to us.
- If you leave a tip under **Profile → Support Smash**, Apple In-App Purchase handles the payment. Apple receives the card details; Smash receives no payment details. A tip doesn't unlock anything or change what the app stores.

## Android only

- Local storage uses Room and DataStore. There is no iCloud sync on Android.
- **Google Drive backup is optional.** Sign-in starts only when you tap **Sign in with Google**. Smash never signs in silently and never syncs in the background.
- Google sign-in asks for your Google account email and access to the app's hidden Drive `appDataFolder` only. Smash uses that access only to upload, restore and delete its own backup files (`smash-backup*.json`). It does not read other Drive files. The email is shown in Settings; Smash does not send it to us or store it on our systems.
- Google Play services is used only for this optional sign-in. In Settings you can delete the Drive backups and sign out or revoke access, which removes Smash's permission from your Google account.
- If you leave a tip under **Settings → Support Smash**, Google Play's one-time products handle the payment. Google receives the payment details; Smash receives no card details. A tip doesn't unlock anything or change what the app stores.
- **Write an app review** opens Google Play. Your rating goes to Google, not to us.

## Children

Smash isn't aimed at children, and we don't knowingly collect information from anyone.

## Changes

If this policy changes, the new version goes in the repository and in both apps. There's no data on our side to migrate, since we don't hold any.

## Contact

Questions: `ciscosub9@users.noreply.github.com`
