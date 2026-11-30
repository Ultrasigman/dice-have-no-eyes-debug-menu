# Dice Have No Eyes Debug Menu

Dice Have No Eyes Debug Menu adds a private playtesting mode to Dice Have No Eyes 1.0, build `2026.11.30-aa562bc`.

From the main menu, open **Options → Accessibility → Debug Menu** and confirm the restart. The game displays **debug mode activated** in the top-right corner throughout the session. During your turn or in the shop, press the backtick key (`` ` ``) to open the panel. You can change the shortcut in **Options → Keybinds** while Debug Mode is active.

Use the left column to add shop credit in ¥, mint physical coins, set unbanked points and multiplier, adjust energy slots and charge, change turns, reset busts, heal dice, spawn d6 or d8, or set a face. Select a tool and use **Apply** or Enter. The right column shows item icons, names, and internal IDs. Search by name or ID and choose **Add**. Use the mouse wheel, drag the scrollbar thumb, or click its track to navigate the list. Tab switches columns, the arrow keys select rows, and Esc closes the panel. The panel uses keyboard and mouse input.

Shop credit supports up to 999,999,999,999 ¥ without creating coin entities. The standard shop applies it to trades and rerolls and carries unused credit to the next shop. Use **Spawn coins** for tests that require physical coins. Board and inventory tools are available during the player's turn. Shop credit can also be granted inside the standard shop.

Debug Mode saves under `debug-menu/data/` in the game profile. The first session copies your ordinary unlocks and settings and starts with a separate run slot. Debug sessions run without Steam achievements, leaderboard submissions, or telemetry, and star and gold-star awards are suppressed. Disable **Debug Menu** from the main menu and confirm the restart to return to your ordinary profile and suspended run.

## Installation

Download `Dice-Have-No-Eyes-Debug-Menu-v0.1.N.zip` from **Releases**. Import it with Mod Manager, or close the game and extract the ZIP into your save folder. The archive installs `src/steam.lua`.

- **Windows** uses `%APPDATA%\dice_have_no_eyes\`.
- **Steam Proton** uses `steamapps/compatdata/4535880/pfx/drive_c/users/steamuser/AppData/Roaming/dice_have_no_eyes/` in your Steam library.

To uninstall, close the game and remove `src/steam.lua`. The ordinary profile loads when the mod is removed. You can keep `debug-menu/` to resume the sandbox after reinstalling.
