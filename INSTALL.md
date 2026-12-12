# Installing Cryptid Forest (and Cryptid Forest 2) on another Mac

There are two games, installed the same way, side by side in Applications:

- **Cryptid Forest**: Hollow Creek, the first game. Download **CryptidForest-mac.zip**.
- **Cryptid Forest 2**: the sequel, starting with the Deep Line under the mountain. Download
  **CryptidForest2-mac.zip**. The first time it opens it brings your character from Cryptid Forest along (name,
  level, money, guns). After that each game keeps its own character and story.

Everything below works the same for both: where it says "Cryptid Forest", read "Cryptid Forest 2" for the sequel.
The two games don't see each other's network games: play Cryptid Forest 2 with a friend who also has Cryptid
Forest 2.

You don't need Godot or anything else on the other Mac. The app works on Apple Silicon and Intel Macs
(macOS 13 or newer on Apple Silicon, macOS 11 or newer on Intel).

## 1. Get the app onto the Mac

Either:

- **Download it**: open the [Releases page](https://github.com/marknakasone85/cryptid-forest/releases)
  and click **CryptidForest-mac.zip** under the newest release, or
- **AirDrop it**: on the Mac that already has it, right-click `CryptidForest-mac.zip` (in the `builds`
  folder) > **Share** > **AirDrop**, and pick the other Mac.

## 2. Install it

1. Double-click **CryptidForest-mac.zip** in Downloads. It unzips into **Cryptid Forest**.
2. Drag **Cryptid Forest** into the **Applications** folder.

## 3. Open it the first time

The app isn't from the App Store, so the first time macOS asks you to confirm it's safe:

1. Open **Applications**, **right-click** (or Control-click) **Cryptid Forest** and choose **Open**,
   then click **Open** again.
2. On newer macOS (Sequoia and later) you may only see **Done** or **Move to Trash**. Click **Done**, then
   open **System Settings > Privacy & Security**, scroll down to the message about "Cryptid Forest" and
   click **Open Anyway**. Enter your Mac password if it asks, then click **Open Anyway** once more.

After that it opens with a normal double-click.

If macOS still won't open it (or says it "is damaged"), open **Terminal** and paste this line, then press Return:

```
xattr -dr com.apple.quarantine "/Applications/Cryptid Forest.app"
```

## 4. Allow the network prompts

The first time you host or look for games, macOS may ask:

- "Do you want the application Cryptid Forest to accept incoming network connections?" Click **Allow**.
- "Cryptid Forest would like to find and connect to devices on your local network." Click **Allow**.

If you clicked "Don't Allow" by mistake, turn it back on in **System Settings > Privacy & Security >
Local Network** (and **Network > Firewall > Options** for incoming connections).

## 5. Play together

Both Macs must be on the **same Wi-Fi** and have the **same version** of the game. After an update,
install the new zip on both Macs (the old one can't join the new one: it says "a different version").

1. On one Mac, click **Host a game**.
2. On the other Mac, wait a moment for the game to appear under **Games on your network** and click
   **Join**.
3. The host picks a difficulty and clicks **Start**.

## Where saves live

Each Mac keeps its own saves in:

```
~/Library/Application Support/Godot/app_userdata/Cryptid Forest/
~/Library/Application Support/Godot/app_userdata/Cryptid Forest 2/
```

The host's Mac keeps the shared world (campaign), and each player's character is saved on their own Mac.
To get there in Finder, press **Shift-Command-G** and paste the path above.

## Updating

Download (or AirDrop) the new zip and drag the new **Cryptid Forest** into Applications, replacing the
old one. Your saves are kept. You may need to do the step 3 "Open Anyway" again for the new version.
