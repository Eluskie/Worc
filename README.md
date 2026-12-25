# Wurk

Find nearby crafters, compare fees, and book profession services in WoW Forever.

## Install

Close WoW. Extract the ZIP and run `Install-Wurk.cmd` on Windows. For a custom game location, copy the `Wurk` folder into `_forever_\Interface\AddOns`. Check that `Wurk\Wurk.toc` is directly inside AddOns.

Start WoW and type `/wurk`. Both players should use version 1.3. To check the connection, use `/wurk test First Last` with the other player's character name.

## Trading

Click Trade once. The crafter's client starts the trade. Both players check the items and gold and confirm in WoW.

## Tests

Run the simulated WoW clients from the repository root with Lua 5.3 or texlua.

```sh
for suite in connection directory orders trade-integration native-tests morechecks edges
do
  texlua "tests/$suite.lua" || exit 1
done
```

Recipe data credits are in [NOTICE.txt](Wurk/NOTICE.txt).
