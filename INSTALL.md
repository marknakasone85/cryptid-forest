# Installing Survive Cryptid Forest, Part 1 and Part 2

Both games are on the [Releases page](https://github.com/marknakasone85/cryptid-forest/releases), under the newest
release. Pick the file for your computer:

| Your computer | Part 1 | Part 2 |
|---|---|---|
| Mac (Apple chip or Intel) | `SurviveCryptidForest-Part1-mac.zip` | `SurviveCryptidForest-Part2-mac.zip` |
| Windows 10 or 11, 64-bit | `SurviveCryptidForest-Part1-windows.zip` | `SurviveCryptidForest-Part2-windows.zip` |
| Linux, 64-bit | `SurviveCryptidForest-Part1-linux.zip` | `SurviveCryptidForest-Part2-linux.zip` |

- **Part 1**: Hollow Creek, the first game.
- **Part 2**: the sequel, starting with the Deep Line under the mountain. The first time it opens it brings
  your character from Part 1 along (name, level, money, guns). After that each game keeps its own character
  and story.

**Had it when it was still called "Cryptid Forest"?** It's the same game with a new name. Put the new one in your
Applications folder, then drag the old **Cryptid Forest** to the Trash. Your character and story stay: they're kept in a
folder of their own, not in the app. Everyone who plays together needs the new version.

You don't need Godot or anything else. Everything below works the same for both games: where it says "Part 1", read "Part 2" for the sequel.
The two games don't see each other's network games: play Part 2 with a friend who also has Part 2.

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
  and click **SurviveCryptidForest-Part1-mac.zip** under the newest release, or
- **AirDrop it**: on the Mac that already has it, right-click `SurviveCryptidForest-Part1-mac.zip` (in the `builds`
  folder) > **Share** > **AirDrop**, and pick the other Mac.

## 2. Install it

1. Double-click **SurviveCryptidForest-Part1-mac.zip** in Downloads. It unzips into a folder with **Survive Cryptid Forest Part 1** in it (and two
   text files with the licences).
2. Drag **Survive Cryptid Forest Part 1** into the **Applications** folder.

## 3. Open it the first time

The app isn't from the App Store, so the first time macOS asks you to confirm it's safe:

1. Open **Applications**, **right-click** (or Control-click) **Survive Cryptid Forest Part 1** and choose **Open**,
   then click **Open** again.
2. On newer macOS (Sequoia and later) you may only see **Done** or **Move to Trash**. Click **Done**, then
   open **System Settings > Privacy & Security**, scroll down to the message about "Survive Cryptid Forest Part 1" and
   click **Open Anyway**. Enter your Mac password if it asks, then click **Open Anyway** once more.

After that it opens with a normal double-click.

If macOS still won't open it (or says it "is damaged"), open **Terminal** and paste this line, then press Return:

```
xattr -dr com.apple.quarantine "/Applications/Survive Cryptid Forest Part 1.app"
```

## 4. Allow the network prompts

The first time you host or look for games, macOS may ask:

- "Do you want the application Survive Cryptid Forest Part 1 to accept incoming network connections?" Click **Allow**.
- "Survive Cryptid Forest Part 1 would like to find and connect to devices on your local network." Click **Allow**.

If you clicked "Don't Allow" by mistake, turn it back on in **System Settings > Privacy & Security >
Local Network** (and **Network > Firewall > Options** for incoming connections).

# On a Windows PC

For 64-bit Windows 10 or 11. The game was built and checked on a Mac, and nobody has told us yet how it runs on a real
PC. If something looks wrong, please [open an issue](https://github.com/marknakasone85/cryptid-forest/issues).

1. Download **SurviveCryptidForest-Part1-windows.zip**, right-click it and choose **Extract All**. (Don't start the game from inside
   the zip.)
2. Open the **Survive Cryptid Forest Part 1** folder and double-click **Survive Cryptid Forest Part 1.exe**.
3. The first time, Windows may say **"Windows protected your PC"**, because the game isn't from a big company. Click
   **More info**, then **Run anyway**.
4. When Windows Firewall asks, tick **Private networks** and click **Allow**. That's how friends on your Wi-Fi find
   your game.

It needs a graphics card that knows Vulkan or DirectX 12 (most from the last eight years or so). If it won't start,
update the graphics driver first. If it's slow, choose **Low** in **Settings**
(when the game runs very slowly, it switches to Low by itself).

# On Linux

For 64-bit PCs. Not tried on a real Linux computer yet either.

1. Download **SurviveCryptidForest-Part1-linux.zip** and unzip it.
2. Start **SurviveCryptidForestPart1.x86_64** in the **Survive Cryptid Forest Part 1** folder: double-click it, or type
   `./SurviveCryptidForestPart1.x86_64` in a terminal in that folder. If it won't start, make it runnable first:
   `chmod +x SurviveCryptidForestPart1.x86_64`.
3. It needs a graphics driver with Vulkan. If your firewall is on, let the game in: UDP ports 24565 and
   24566, and for Part 2 24575 and 24576.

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
Beside each save is the one before it (`.bak`): the game uses it by itself if the newest one is ever broken.

## Updating

Download the new zip. On a Mac (AirDrop works too), drag the new **Survive Cryptid Forest Part 1** into Applications, replacing the old
one; you may need to do the "Open Anyway" step again. On a PC or Linux, replace the old folder. Your saves are kept.
