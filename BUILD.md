# ClickPod - MP3 player with click wheel UI (iOS 7.0 - 7.1.2, jailbroken)

Plays .mp3/.m4a/.aac/.wav files from /var/mobile/Music, /var/mobile/Media/Music and the app's Documents folder.

## Controls (on the wheel)
- MENU: show / hide the menu. The first row is "Theme: Blue / Black" - press the center button on it to switch (remembered).
- Top of the screen: album cover (from the file's tags) with the song name and artist - album underneath
- Rotate finger around the ring: scroll the list (when open) or change volume
- Center button: play/pause, or play the highlighted song when the list is open
- Right / left: next / previous (hold to fast-forward / rewind)
- Bottom: play / pause

## Build on Windows 11 (WSL2 Ubuntu)
1. Install WSL: `wsl --install -d Ubuntu`, then open Ubuntu.
2. `sudo apt update && sudo apt install -y git curl build-essential fakeroot rsync zip perl dpkg`
3. Install Theos: `bash -c "$(curl -fsSL https://raw.githubusercontent.com/theos/theos/master/bin/install-theos)"`
4. Put an iOS 9.3 SDK in ~/theos/sdks (https://github.com/theos/sdks).
5. Copy this folder into WSL, then: `export THEOS=~/theos && make package && ./make-ipa.sh`

Output: `packages/com.clickpod.app_1.0.0_iphoneos-arm.deb` and `ClickPod.ipa`.

## Or build in the cloud (no setup)
Push this folder to a GitHub repo; Actions > "Build ClickPod" > Run workflow; download the artifact.

## Install on the iPhone
- .deb: copy to the phone (iFunBox / SFTP) and run `dpkg -i file.deb && uicache` in MobileTerminal / SSH, or open it with Filza.
- .ipa: install AppSync Unified from Cydia first (needed on jailbroken iOS 7 for unsigned/fake-signed IPAs), then install the IPA with iMazing or Cydia Impactor.
The .deb installs to /Applications as a system app, which is what lets it read /var/mobile/Music.
