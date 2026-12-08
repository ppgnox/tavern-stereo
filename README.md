# Tavern Stereo

See what’s playing in Spotify Desktop and control playback and volume from a movable card inside World of Warcraft: Forever.

## Install on Windows

Download `TavernStereo-Setup-x64.exe` from the release that matches your addon version. Choose your `_forever_` folder in setup to install the addon, its texture files, and the Spotify helper. You can start the helper immediately and choose whether it starts when you sign in to Windows. [Tavern Stereo releases](https://github.com/ppgnox/tavern-stereo/releases)

Fully restart WoW after your first install. If you're updating an existing installation of My Music or Tavern Stereo, run `/reload` with WoW open. **Start Tavern Stereo Helper** and **Stop Tavern Stereo Helper** are available from the Windows Start menu.

Version 0.1.19 aligns the OneForAll playback bars with the song title and leaves a small gap before the first letter. If you're upgrading from a version before 0.1.17 and the bar still reserves too much space after a reload, fully restart WoW so it discovers the title-width textures.

The CurseForge download contains the addon. If you installed it first, run the same Windows setup to add the helper and texture data files. The setup also works by itself on a fresh installation. The whole player is listed under one Tavern Stereo checkbox.

## In WoW

- Start a track in Spotify Desktop. Hover over the card for the artist, progress, and playback buttons. Use the slider and speaker button to adjust or mute Spotify’s local audio. Drag the card by its header to move it.
- Left-click the minimap icon to show or hide the card. Right-click for settings or drag the icon to move it around the minimap.
- In **OneForAll**, enable **Tools → Info bar**, right-click an empty part of the bar, and tick **Other addons → Tavern Stereo**. The item fits the current song title and shows four animated bars while it plays, even when the player card is hidden. Hover for the artist, left-click to show or hide the card, or right-click for playback controls and settings.
- If you see **Waiting for helper** after switching windows, bring WoW back to the foreground. To reconnect immediately, right-click the song item and choose **Retry connection**.
- Open `/tavernstereo settings` to preview Small, Standard, and Large sizes, keep playback controls open, or hide playback controls in combat. You can also show or hide the card and minimap icon, lock the card, or reset its position.
- Under **Card skin**, choose **ElvUI Style**, **EllesmereUI Style**, **SpartanUI Style**, **ConsolePort Style**, **GW2 UI Style**, or **LuckyoneUI Style**. All six are built in. When the corresponding UI supplies colors, fonts, or bar textures, the same choice uses them and displays the addon's name. Choose **Tavern Stereo** to restore the original look.
- In WoW’s Key Bindings, look for **Tavern Stereo** to assign Play/Pause, Previous, Next, and Mute. A keypress also works with the card hidden.
- When Spotify allows seeking, hover over the timeline to see a timestamp and click to jump there. Install the matching helper and addon for whole-second timing on long recordings. If the updated card still shows the old approximate duration after `/reload`, fully restart WoW so it can discover the new texture files.
- To lower Spotify during boss fights, enable the encounter volume setting and choose your percentage. It only lowers music that is louder than your chosen level. Changing the volume yourself during the fight takes priority. Leaving WoW for another window also releases the cap for that encounter.
- If an addon such as OpenMap groups your minimap buttons, look for Tavern Stereo in its button tray.

This release targets WoW Forever 1.60.1 on Windows x64. The helper reads the local Windows media session for Spotify Desktop.

### What each UI shares

| UI | What Tavern Stereo uses |
| --- | --- |
| ElvUI | The active backdrop, border, accent, font, and bar texture. |
| EllesmereUI | The panel color, accent, and font from its skin API. If the bronze preset stays active, check **Blizzard Skins+ → Window Skins → Third-Party Addons** for **MyMusic**. |
| SpartanUI | The active accent, global font, and SpartanUI’s default bar texture when available. |
| ConsolePort | The background, highlight, and accent colors of the radial menu. |
| GW2 UI | Frame and text colors, the active font, and the target frame’s configured health-bar texture. Changes refresh when GW2 UI settings close. |
| LuckyoneUI | Its Expressway font in standalone mode. Luckyone Main and Healing layouts also supply their ElvUI colors, font, and bar texture. |

## Startup and repair

On a first install, **Start the Spotify helper when I sign in** is checked by default. On an upgrade, setup remembers your existing startup choice. You can change it in setup or open **Start Tavern Stereo Helper** from the Windows Start menu whenever you want to run it.

If the card shows no active track, start playback in Spotify Desktop. After a previously working connection drops, your first click back in WoW can trigger a reconnect. If **Waiting for helper** persists, open **Start Tavern Stereo Helper** from the Windows Start menu, then click **Retry now** on the card. If the helper ever stops because of an unexpected error, it records the reason in `TavernStereo-Helper.log` in your Windows temporary folder (type `%TEMP%` into File Explorer's address bar); include that file when reporting a problem. If the card says **Helper update needed**, your helper is older than the addon (an addon manager can update the addon without it): run the Tavern Stereo Setup with the version the card names, then restart WoW. Run the Windows installer if the card asks for setup. If it asks for a reload, type `/reload` to refresh WoW’s texture paths.

## Uninstall

Close WoW, then go to **Windows Settings → Apps → Installed apps → Tavern Stereo → Uninstall**. Windows 10 calls this list **Apps & features**. Confirm removal to stop the helper and remove the installed addon, texture data files, Windows startup entry, and Start menu shortcuts. Your saved card settings are kept for a reinstall.

If CurseForge manages Tavern Stereo, remove it from that app’s installed list as well so the addon manager stops managing it. If you installed 0.1.5, run the current setup once to add the Windows uninstall entry.

## Register a skin from another addon

Add `## OptionalDeps: MyMusic` to your TOC so Tavern Stereo loads first when enabled. Give your skin a unique ID and register it when your addon loads. Register the same ID again after a profile change to update the player's selected skin.

```lua
if TavernStereoSkins then
    TavernStereoSkins.Register("MyAddon_Slate", "Slate", {
        background = { 0.06, 0.08, 0.10, 0.95 },
        border = { 0.25, 0.29, 0.34 },
        accent = { 0.45, 0.80, 0.95 },
    })
end
```

Colors use RGB or RGBA values from 0 to 1. Optional fields are `text`, `muted`, `brand`, and WoW file paths for `font` and `statusbar`. The font applies to the card’s Lua labels. Spotify title and artist artwork keeps its bundled lettering and takes the skin’s tint. If your registered skin is unavailable, Tavern Stereo displays its original look and remembers the selection.

## Build from source

On Windows with PowerShell 7 and the .NET 10 SDK, run `./Build-Installer.ps1` to create the self-contained setup in `dist`. The first build needs access to NuGet to restore the Windows runtime packs. Run `./Build-AddonZip.ps1` for the addon-only ZIP. The addon uses the original `MyMusic` folder and saved variables so an update carries over card placement.
