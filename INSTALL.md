# Installing Cryptid Forest and Cryptid Forest 2

Both games are on the [Releases page](https://github.com/marknakasone85/cryptid-forest/releases), under the newest
release. Pick the file for your computer:

| Your computer | Cryptid Forest | Cryptid Forest 2 |
|---|---|---|
| Mac (Apple chip or Intel) | `CryptidForest-mac.zip` | `CryptidForest2-mac.zip` |
| Windows 10 or 11, 64-bit | `CryptidForest-windows.zip` | `CryptidForest2-windows.zip` |
| Linux, 64-bit | `CryptidForest-linux.zip` | `CryptidForest2-linux.zip` |

- **Cryptid Forest**: Hollow Creek, the first game.
- **Cryptid Forest 2**: the sequel, starting with the Deep Line under the mountain. The first time it opens it brings
  your character from Cryptid Forest along (name, level, money, guns). After that each game keeps its own character
  and story.

You don't need Godot or anything else. Everything below works the same for both games: where it says "Cryptid Forest", read "Cryptid Forest 2" for the sequel.
The two games don't see each other's network games: play Cryptid Forest 2 with a friend who also has Cryptid
Forest 2.

**The very first start can take a few minutes** while your computer gets the graphics ready. After that it takes seconds.

- [On a Mac](#on-a-mac)
- [On a Windows PC](#on-a-windows-pc)
- [On Linux](#on-linux)
- [Play together](#play-together)

# On a Mac

It works on Apple Silicon and Intel Macs (macOS 13 or newer on Apple Silicon, macOS 11 or newer on Intel).

## 1. Get the app onto the Mac

Either:

- **Download it**: open the [Releases page](https://github.com/marknakasone85/cryptid-forest/releases)
  and click **CryptidForest-mac.zip** under the newest release, or
- **AirDrop it**: on the Mac that already has it, right-click `CryptidForest-mac.zip` (in the `builds`
  folder) > **Share** > **AirDrop**, and pick the other Mac.

## 2. Install it

1. Double-click **CryptidForest-mac.zip** in Downloads. It unzips into a folder with **Cryptid Forest** in it (and two
   text files with the licences).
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

# On a Windows PC

For 64-bit Windows 10 or 11. The game was built and checked on a Mac, and nobody has told us yet how it runs on a real
PC. If something looks wrong, please [open an issue](https://github.com/marknakasone85/cryptid-forest/issues).

1. Download **CryptidForest-windows.zip**, right-click it and choose **Extract All**. (Don't start the game from inside
   the zip.)
2. Open the **Cryptid Forest** folder and double-click **Cryptid Forest.exe**.
3. The first time, Windows may say **"Windows protected your PC"**, because the game isn't from a big company. Click
   **More info**, then **Run anyway**.
4. When Windows Firewall asks, tick **Private networks** and click **Allow**. That's how friends on your Wi-Fi find
   your game.

It needs a graphics card that knows Vulkan or DirectX 12 (most from the last eight years or so). If it won't start,
update the graphics driver first. If it's slow, choose **Low** in **Settings**
(when the game runs very slowly, it switches to Low by itself).

# On Linux

For 64-bit PCs. Not tried on a real Linux computer yet either.

1. Download **CryptidForest-linux.zip** and unzip it.
2. Start **CryptidForest.x86_64** in the **Cryptid Forest** folder: double-click it, or type
   `./CryptidForest.x86_64` in a terminal in that folder. If it won't start, make it runnable first:
   `chmod +x CryptidForest.x86_64`.
3. It needs a graphics driver with Vulkan. If your firewall is on, let the game in: UDP ports 24565 and
   24566, and for Cryptid Forest 2 24575 and 24576.

# Play together

All the computers must be on the **same Wi-Fi** and have the **same version** of the game (it's on the first screen).
Macs, Windows PCs and Linux computers should all be able to play together (only tried on Macs so far). After an update, install the new version on every
computer: an old one can't join a new one (it says "a different version").

1. On one computer, click **Host a game for friends**.
2. On the others, wait a moment for the game to appear under **Games on your network** and click **Join**.
3. The host picks a difficulty and clicks **Start**.

**It isn't showing up?**

- On a Mac: look in **System Settings > Privacy & Security > Local Network**. The game has to be switched on.
- On a PC: the Wi-Fi has to be a **Private network** (Settings > Network & internet > Wi-Fi > your network). Windows
  hides games on a Public one.
- Not a guest network, and no VPN.

## Where saves live

Each computer keeps its own saves, in a folder for each game:

- **Mac:** `~/Library/Application Support/Godot/app_userdata/Cryptid Forest/` (in Finder, press **Shift-Command-G** and
  paste it)
- **Windows:** `%APPDATA%\Godot\app_userdata\Cryptid Forest\` (paste it into the File Explorer address bar)
- **Linux:** `~/.local/share/godot/app_userdata/Cryptid Forest/`

The host's computer keeps the shared world (campaign), and each player's character is saved on their own computer.

## Updating

Download the new zip. On a Mac (AirDrop works too), drag the new **Cryptid Forest** into Applications, replacing the old
one; you may need to do the "Open Anyway" step again. On a PC or Linux, replace the old folder. Your saves are kept.
