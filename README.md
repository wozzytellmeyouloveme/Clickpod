# ClickPod

An iPod-style MP3 player for jailbroken iPhones running iOS 7 (built for iOS 7.1.2, tested target: iPhone 4). The whole screen is a click wheel.

Plays `.mp3`, `.m4a`, `.aac`, `.wav` and `.aif` files. Shows the album cover, song name and album, with a blue and a black theme.

## Controls

| Control | What it does |
|---|---|
| **MENU** (top of the wheel) | Open / close the list. The first row is **Theme: Blue / Black**, the rest are your songs |
| Slide a finger around the ring | Move through the list. With the list closed, it changes the volume |
| **Center button** | Play / pause. With the list open, it plays the highlighted song or switches the theme |
| **Right / left** | Next / previous track. Hold either one to fast-forward or rewind |
| **Bottom** | Play / pause |

The list starts on your first song. Slide counter-clockwise to reach the Theme row at the top.

Songs are read from `/var/mobile/Music`, `/var/mobile/Media/Music`, `/var/mobile/Media/Downloads` and the app's Documents folder. Album art and names come from the tags in each file.

## 1. Get the app file (no Mac needed)

GitHub builds the app for you:

1. Open the **Actions** tab of this repo.
2. Click the newest run (a green check mark). If you want a new build, choose **Build ClickPod** on the left and click **Run workflow**.
3. At the bottom of the run page, under **Artifacts**, download **ClickPod** and unzip it.
4. Inside is `com.clickpod.app_1.0.0_iphoneos-arm.deb`. This is the file to install. `ClickPod.ipa` is optional (see the note at the end).

## 2. Install on the iPhone

You need Cydia and a way to copy files, for example WinSCP on Windows.

1. In Cydia, install **OpenSSH**.
2. Put the iPhone on the same Wi-Fi as your PC and find its IP address in Settings > Wi-Fi (tap the blue (i)).
3. In WinSCP, log in with protocol **SFTP**, the iPhone's IP address, port **22**, user `root` and password `alpine`.
4. Copy the `.deb` file into `/var/root/`.
5. Open the terminal with **Ctrl+T** (accept the "open a separate shell" question) and run these one at a time:

```
dpkg -i /var/root/com.clickpod.app_1.0.0_iphoneos-arm.deb
su mobile -c uicache
killall SpringBoard
```

The screen goes black for a few seconds, then the ClickPod icon appears. If it doesn't, restart the phone fully.

6. Change the default password and remove OpenSSH when you are finished (see Security).

## 3. Add music

Copy your music files into `/var/mobile/Music` (create the folder if needed), then run:

```
chown -R mobile:mobile /var/mobile/Music
```

Do not put music in `/var/root/Music`. The app runs as the `mobile` user and cannot read root's folder.

## Updating

Download the newest artifact and repeat the three commands in step 2.5. Using `dpkg -i` replaces the old version even if the version number is the same. Delete any old `.deb` files from `Media/Cydia/AutoInstall` so that they do not reinstall on reboot.

## Troubleshooting

| Problem | Fix |
|---|---|
| No icon after install | Run `su mobile -c uicache`, then `killall SpringBoard`, then restart the phone. Check that `/Applications/ClickPod.app/Info.plist` exists (`ls -la /Applications/ClickPod.app`) |
| `uicache` says "cannot open cache file" | Run it as the mobile user: `su mobile -c uicache` |
| "No songs found" | Songs must be in `/var/mobile/Music` and owned by `mobile` (run the `chown` command above) |
| No Theme row in the list | You have an old version installed. Download the newest build and reinstall with `dpkg -i` |
| Build fails in GitHub Actions | Open the failed run, click the red step and read the last lines of its log |

## Security

`alpine` is the default password on every jailbroken iPhone. While OpenSSH is installed, anyone on your network can log in. Change the password with `passwd` in the terminal (and `passwd mobile`), or uninstall OpenSSH from Cydia when you are done.

## Building yourself

The project uses [Theos](https://theos.dev). Build it with:

```
make package FINALPACKAGE=1
```

The GitHub Actions workflow in `.github/workflows/build.yml` does this on Linux and uploads the `.deb` and `.ipa`. `Info.plist` and the theme images live in `Resources/`.

## Note about the IPA

`ClickPod.ipa` is a fake-signed app for use with AppSync Unified and tools like iMazing. An IPA installs as a sandboxed user app, so it can only read its own Documents folder and not `/var/mobile/Music`. For normal use, install the `.deb`.
