<p align="center">
  <img src="icon.png" alt="ClickPod icon" width="140">
</p>

<h1 align="center">ClickPod</h1>

<p align="center">An iPod-style MP3 player for jailbroken iPhones on iOS 7</p>

---

Built for iOS 7.1.2 and tested on an iPhone 4. The whole screen is a click wheel.

Plays `.mp3`, `.m4a`, `.aac`, `.wav` and `.aif` files. Shows the album cover, song name and album, with a blue and a black theme.

## Controls

| Control | What it does |
|---|---|
| **MENU** (top of the wheel) | Open / close the list. The first row is **Theme: Blue / Black**, then your playlists (**All Songs** first) |
| Slide a finger around the ring | Move through the list. With the list closed, it changes the volume |
| **Center button** | Play / pause. With the list open, it opens the highlighted playlist, plays the highlighted song, switches the theme, or leaves the playlist when the pinned **Leave playlist** bar is highlighted |
| **Hold the center button** (list open) | Options for the highlighted row: add a song to a playlist, remove it from one, or delete a playlist. Touching and holding a row does the same |
| **Right / left** | Next / previous track. Hold either one to fast-forward or rewind |
| **Bottom** | Play / pause |

The list starts on **All Songs**. Slide counter-clockwise to reach the Theme row at the top.

## Playlists

- **All Songs** is the default playlist. It holds every song the app can find, and it is rebuilt each time you open the list, so songs you add later show up in it automatically.
- Open a playlist with the center button. Inside it, a **Leave playlist** bar is pinned at the top of the list and does not scroll with the songs. Slide counter-clockwise past the first song to highlight it and press the center button, or tap it.
- Next / previous follow the playlist you started the song from. New songs join that playlist's queue too.
- **Make a playlist on the phone:** at the top level of the list, choose **+ New playlist** and type a name.
- **Add a song to a playlist:** highlight the song (in All Songs or any playlist) and **hold the center button** (or touch and hold the row). Pick **Add to <playlist>**, or **+ New playlist...** to create one with that song in it. A check mark means the song is already in that playlist. **Cancel** is pinned at the top.
- **Remove a song:** inside a playlist you made, hold the song and pick **Remove from <playlist>**. The song file stays on the phone and in All Songs.
- **Delete a playlist:** at the top level, hold a playlist you made and confirm. All Songs and folder playlists can't be deleted.
- **Make your own playlists with folders:** every sub-folder of `/var/mobile/Music` becomes a playlist with the folder's name, for example `/var/mobile/Music/Workout/song.mp3` goes into a playlist called Workout (and into All Songs as well). Remember to run `chown -R mobile:mobile /var/mobile/Music` after copying.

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

Download the newest artifact and repeat the three commands in step 2.5. Using `dpkg -i` replaces the old version even if the version number is the same.

Cydia's AutoInstall folder (`/var/mobile/Media/Cydia/AutoInstall`) did **not** work on the iPhone 4 on iOS 7.1.2 this was tested on, so use the SSH + `dpkg -i` method above.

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

---

## Make your own music player app (prompt for an AI assistant)

Want your own version, with a different look, controls or features? Copy the prompt below into an AI assistant (Claude or similar), fill in the parts in `[brackets]`, and attach your own UI image or images. Then follow the install guide above.

````text
I want you to build a music player app for a jailbroken iPhone and give me
everything I need to get an installable file without a Mac.

MY PHONE
- Model: [e.g. iPhone 4, 8 GB]
- iOS version: [e.g. 7.1.2], jailbroken, with Cydia
- My PC: [e.g. Windows 11]. I have no Mac.

WHAT THE APP SHOULD LOOK LIKE
- I attached [N] image(s) to use as the user interface: [describe, e.g. an
  iPod click wheel on a blue background].
- Where things go: [e.g. album cover at the top, song name and album under it].
- Extra themes: [e.g. a black version using my second image].

WHAT IT SHOULD DO
- Play [mp3 / m4a / wav] files from /var/mobile/Music.
- Controls: [e.g. play/pause, next, previous, hold to fast-forward,
  rotate a finger around the wheel for volume and list scrolling, a menu
  with a song list and a theme switch].
- Show album art, song title, artist and album from the file tags.
- Keep playing with the screen locked.

TECHNICAL REQUIREMENTS (please follow these, they come from real problems)
1. Build with Theos in Objective-C, not Swift and not Xcode. Use a recent
   iOS SDK (9.3 works) with a deployment target of my iOS version, and build
   only the architecture my phone needs (armv7 for iPhone 3GS up to 5,
   arm64 for the 5s and later).
2. Put Info.plist inside Resources/. If it is in the project root, Theos
   leaves it out and the app has no home screen icon.
3. Package it as a .deb, not only an .ipa. A .deb installs into
   /Applications and can read /var/mobile/Music. An .ipa is sandboxed.
   Also make an .ipa if I ask for one.
4. Write a GitHub Actions workflow that builds the .deb on ubuntu-latest
   using the Randomblock1/theos-action action, so I can build without a Mac.
   Do not use macos-13, that runner has been retired. Run the IPA script
   with `bash make-ipa.sh`, because files uploaded through the GitHub
   website lose their executable flag.
5. Make the code work with the first screen size: compute touch areas from
   the image size and position, and keep those numbers as constants at the
   top of the file so I can adjust them.
6. Check the code compiles for my architecture before giving it to me,
   and be honest about what you could not test on a real device.

WHAT I WANT BACK
- A zip of the whole project, and a short step-by-step guide for a beginner:
  how to put it on GitHub through the website, how to run the build, how to
  download the .deb, and how to install it on my phone.
- For installing, use OpenSSH from Cydia plus WinSCP, then run:
    dpkg -i /var/root/<file>.deb
    su mobile -c uicache
    killall SpringBoard
  (Cydia AutoInstall did not work for me. uicache must run as the mobile
  user.)
- Tell me to copy music to /var/mobile/Music and run
  `chown -R mobile:mobile /var/mobile/Music`, and to change the default
  SSH password (alpine) or remove OpenSSH afterwards.
- If a build fails, I will paste the log, so tell me which step's log to
  copy.
````

Tips for better results:
- Attach clean, flat images, and mark on a copy where the cover art and text should go (a red box and a blue box worked well).
- Tell it your exact iPhone model, since that decides the architecture and screen size.
- Change one thing at a time, and test each build on your phone before asking for the next change.
