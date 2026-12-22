# Checks on a real phone

## Already checked on an emulator

Updates (1.6, Android 15): the update notice, the permission, download and checksum, Android's confirmation, data kept, "NextFit is updated" afterwards, and an update without a question once the installed version has the permission. Not seen there: the background check, because WorkManager cannot be made to run early.


Version 1.5.1, release build, Android 15 with Google's launcher, 21 December 2026: rows 1 to 3, 5 to 10 and 12 of the logo table, rows 1, 3 and 4 of the widget table, reminders with the app closed, permissions, camera, gallery, sharing a picture, the unattended Sunday (plan at 3 AM, message at 7 PM), light and dark weeks, and the connection to the server with a wrong token.

## What only the phone can show

1. Install, press Allow three times, then Settings → Test alarms and lock the phone. "Done" must work with the app closed.
2. Leave the app and look at the icon the next morning: did the launcher keep its place on the home screen? If not, turn off "Change app icon with the day".
3. After one night: did the reminders come? If not, turn on Autostart for NextFit in the phone's settings.
4. Add the widget and make it smaller and larger.
5. Turn on themed icons, if the phone has them.
6. Scroll and switch tabs: is it smooth?
7. Settings → Server: address and token, then add the body photo and clothes.
8. Settings → App updates says "Up to date". At the next release: the notice comes, the first update asks twice (allow, confirm), later ones go through by themselves.

The full list below is for a problem, or for a large change.

## Install

    adb install -r app/build/app/outputs/flutter-apk/app-release.apk

Or copy the file to the phone and open it. It updates an installed NextFit and keeps its data. The app needs Android 8 or newer.

After updating from 1.4 or older, an icon that was placed on the home screen may be gone once: put it back from the app list.

## Before changing the date

Turn off "Set time automatically" in the phone's date settings, and turn it on again at the end. Do this before adding real clothes and outfits: the app counts skipped days as worn.

Settings → "This week starts with" shows whether Monday is Classic or Casual. The days alternate from there.

## Logo

| # | Do this | Expect |
|---|---|---|
| 1 | Set the date to a classic day, open the app, leave it with Home, wait 5 seconds | Green icon with collar and tie on the start screen, on Home and in the launcher |
| 2 | The same with a casual day | Black and gold icon with hood |
| 3 | The same with a Sunday | Grey sleeping hanger |
| 4 | On each of these days: Settings → Test alarms, lock the phone, wait a minute | The notification has the day's icon and accent colour |
| 5 | Set the clock to 23:58 on a Saturday, leave the app, wait 3 minutes | Launcher and widget change to the day off without opening the app |
| 6 | Set the clock to 18:58 on a weekday with an outfit, wait 3 minutes | The widget says "Tomorrow", its colour and the launcher icon stay on today |
| 7 | Keep the app open over midnight | The header changes within a minute; the launcher icon changes only after you leave the app |
| 8 | Leave a 7 PM notification unopened until after midnight, then tap it | The app opens |
| 9 | Restart the phone at 23:50, unlock it, wait until after midnight | The icon still changes |
| 10 | Turn off "Change app icon with the day", leave the app | The icon goes back to classic and stays there; the widget still follows the day |
| 11 | Android 13 or newer: turn on themed icons | The mark shows in the wallpaper's colours |
| 12 | Add a photo with the camera on a day when the icon still has to change | The photo arrives, the icon changes after you leave the app |

## Widget

| # | Do this | Expect |
|---|---|---|
| 1 | Hold the home screen → Widgets → NextFit | A 4×2 card with logo and today's outfit |
| 2 | Make it one row high, then larger | The text never shows half a line |
| 3 | Press "Not this one" on Home | The widget shows the new outfit |
| 4 | Open another tab, leave the app, press the widget | Home opens |

## Reminders

Settings → Test alarms → lock the phone → the reminder comes within a minute, and "Done" works while the app is closed.

If anything fails, write down the phone model, the Android version and the launcher.
