# Worc

Find a crafter in WoW Forever, compare fees and book a recipe.

## Install

Close WoW, extract the ZIP and run `Install-Wurk.cmd` on Windows. For a custom location, copy the `Wurk` folder into `_forever_\Interface\AddOns`. Keep the folder name to preserve existing settings. The map is included.

## Use

Open `/worc` or `/wurk`. Both players need the add-on.

- **Find** a recipe to see online guildmates who know it first. Select a crafter and choose **Request** to book at the listed fee.
- **Whisper** opens a draft for a guildmate who knows the recipe but isn’t taking orders. You decide whether to send it. Worc shares no price or location for these matches.
- **Work** opens your professions. Scan your recipes and switch on **Available for orders** to take bookings. With it off, guildmates using the updated add-on can still find recipes you know while you’re online. Public searches won’t list you.
- **Trade** requests a trade from the crafter. Both players check and confirm the exchange in WoW.

Use `/worc test First Last` to check the connection.

## Tests

Run the simulated clients from the repository root with Lua 5.3 or texlua.

```sh
for suite in guild map-panel connection directory orders trade-integration native-tests meet-map morechecks edges
do
  texlua "tests/$suite.lua" || exit 1
done
```

[Recipe data credits](Wurk/NOTICE.txt)
