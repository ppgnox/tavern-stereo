# Tavern Stereo

See what’s playing in Spotify Desktop and control playback and volume from a movable card inside World of Warcraft: Forever.

## Install on Windows

Get `TavernStereo-Setup-x64.exe` from **Releases**. It installs the WoW addon, its texture data files, and the background helper together. Choose your `_forever_` folder in setup. You can start the helper immediately and choose whether it starts when you sign in to Windows.

Fully restart WoW after your first install. If you're updating an existing installation of My Music or Tavern Stereo, run `/reload` with WoW open. **Start Tavern Stereo Helper** and **Stop Tavern Stereo Helper** are available from the Windows Start menu.

The CurseForge download contains the addon. If you installed it first, run the same Windows setup to add the helper and texture data files. The setup also works by itself on a fresh installation. The whole player is listed under one Tavern Stereo checkbox.

## In WoW

- Start a track in Spotify Desktop. Hover over the card for the artist, progress, and playback buttons. Use the slider and speaker button to adjust or mute Spotify’s local audio. Drag the card by its header to move it.
- Left-click the minimap icon to show or hide the card. Right-click for settings or drag the icon to move it around the minimap.
- In settings, show or hide the card or minimap icon, lock the card in place, or reset its position. `/tavernstereo settings` opens the same panel if the icon is hidden.
- If an addon such as OpenMap groups your minimap buttons, look for Tavern Stereo in its button tray.

This release targets WoW Forever 1.60.1 on Windows x64. The helper reads the local Windows media session for Spotify Desktop.

## Startup and repair

Setup's **Start the Spotify helper when I sign in** option is checked by default. With it enabled, Windows starts the helper when you sign in after a reboot. If the helper closes during a session, open **Start Tavern Stereo Helper** from the Windows Start menu.

If the card stops updating, make sure a track is playing in Spotify Desktop, then use the **Stop Tavern Stereo Helper** and **Start Tavern Stereo Helper** shortcuts. Use `/reload` if WoW still shows the old state or the card asks to reconnect. Rerun setup to repair missing files.

## Uninstall

Close WoW, then go to **Windows Settings → Apps → Installed apps → Tavern Stereo → Uninstall**. Windows 10 calls this list **Apps & features**. Confirm removal to stop the helper and remove the installed addon, texture data files, Windows startup entry, and Start menu shortcuts. Your saved card settings are kept for a reinstall.

If CurseForge manages Tavern Stereo, remove it from that app’s installed list as well so the addon manager stops managing it. If you installed 0.1.5, run the current setup once to add the Windows uninstall entry.
