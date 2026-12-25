# Worc

Find a crafter in WoW Forever, compare fees and book a recipe.

## Install

Close WoW, extract the ZIP and run `Install-Wurk.cmd` on Windows. For a custom location, copy the `Wurk` folder into `_forever_\Interface\AddOns`. Keep the folder name to preserve existing settings. The map is included.

## Use

Open `/worc` or `/wurk`. Both players need the add-on.

- **Find** a recipe. Click the pin to preview a location or the crafter’s name to book. Orange marks the other player and blue marks you.
- **Work** opens your professions. Scan your recipes, set a fee and switch availability on.
- **Trade** requests a trade from the crafter. Both players check and confirm the exchange in WoW.

Use `/worc test First Last` to check the connection.

## Tests

Run the simulated clients from the repository root with Lua 5.3 or texlua.

```sh
for suite in connection directory orders trade-integration native-tests meet-map morechecks edges
do
  texlua "tests/$suite.lua" || exit 1
done
```

[Recipe data credits](Wurk/NOTICE.txt)
