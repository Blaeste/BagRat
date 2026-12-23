<p align="center">
  <img src="logo-512.png" alt="Bag Rat logo" width="128" height="128">
</p>

<h1 align="center">Bag Rat</h1>

<p align="center"><b>Bags, Bank &amp; Inventory Sorting for WoW Forever</b></p>

<p align="center">One clean window for your bags, your bank and your guild bank, built for <b>WoW Forever</b> (1.60.1). English and French · v0.4.0</p>

<p align="center"><a href="https://www.curseforge.com/wow/addons/bag-rat-all-in-one-bags-bank-sort-forever">Download on CurseForge</a> · <a href="https://github.com/Blaeste/BagRat/releases/latest">Latest release</a></p>

---

**Bag Rat** is a bag addon for World of Warcraft (WoW Forever). It replaces your bags, your bank and your guild bank with one clean inventory window: everything in one bag, or sorted into categories. Search, sort fast, lock the items you want to keep, and see at a glance what to sell. Your rat keeps an eye on the free space.

It is built for WoW Forever first: the character bank tabs, quivers, ammo pouches, soul bags, profession bags and the reagent bag are all read correctly.

![Bags and bank sorted into categories](gallery/br-1-bags-and-bank.png)

## Why Bag Rat?

- **Keep or toss?** Every quest item shows a green tick, a red cross or a question mark, with the reason in its tooltip. Best with Questie installed. Nothing is ever deleted.
- **See what to sell**: blue for the auction house, gold for a vendor, purple for disenchanting (with Hammer & Dust). One button sells your greys.
- **One bag or categories**: switch your inventory view with one click.
- **Search bags and bank at once**: by name, quality, item level, slot or type.
- **Fast, safe sort**: locked items never move, and nothing runs in combat.

## All features

- **Categories by default**: New, Equipment, Consumables, Trade goods, Quest, Ammo, Recipes, Bags, Keys, Misc and Greys. Click a header to fold it.
- **One-bag view**: one button switches to a single bag with every slot in its real place, special bags drawn apart.
- **Doesn't freeze your game**: a burst of loot gives one refresh, not one per item. A stack that grows only changes its number. The window never jumps under your mouse while you hold an item or just clicked.
- **Search**: by name (accents and case don't matter), quality (`q:epic`, `q:épique`), item level (`ilvl>=60`), type (`t:armor`), slot (`s:head`), and `new`, `quest`, `junk`, `bound`, `locked`. Combine words, use `|` for OR and `!` for NOT.
- **Put items where you want**: in the category view, drag an item onto another item or a category header. Your choice is remembered for each character.
- **Drawers**: hide quest items or keys in a header you click to open, even in the one-bag view (options).
- **Items to sell** (option): blue for the auction house, gold for a vendor, purple for disenchanting. The sort groups them at the end of the bag, apart from what you keep. Or show them as separate sections. Greys always count as vendor; the rest needs Hammer & Dust.
- **Item level on gear**: weapons, armor and jewelry show their item level on the icon, in the color of their quality. Left, center, right or hidden (options).
- **Tracking bar**: your watched currencies at the bottom of the bags, plus any item you middle-click (portal runes, reagents, ammo), with its total count. Red when you run out.
- **Keep or toss**: quest items tell you if a quest still needs them (best with Questie installed). Advice only, nothing is ever deleted.
- **Sell icons**: a coin on greys. If you use Hammer & Dust, also a coin, a disenchant icon or an auction gavel on what is worth it. Without it, Bag Rat works just the same.
- **Fast, safe sorting**: Bag Rat sends independent moves together. It never puts an item into a special bag that can't hold it, stops in combat, and never loops forever.
- **Lock slots or items**: turn on lock mode (padlock button), click a slot to lock it, Shift+click to lock that item everywhere. Locked items are never moved by the sort and never sold by the sell button. Move one by hand and its padlock follows.
- **Guild bank** (new): the same views, search, colors and sort, one tab at a time, following your rank's rights. Sorting a tab asks for a second click, because the whole guild sees the result. Money, log and tab purchase stay in the game window, one click away.
- **Are you sure?**: Bag Rat asks before you sell a locked item to a vendor. With Hammer & Dust, it also asks when the item is better off at the auction house or disenchanted, and the other way round.
- **Bank**: the same window style and the same search, with the right icons for the bank tabs (no more "?"). One button deposits your reagents.
- **Greys**: greyed out in the bags. At a merchant, one button sells them. Bag Rat never sells on its own and never deletes anything.
- **New items** glow until you hover them (can be turned off). Free space is always visible, with a small rat on the gauge.
- **Looks like the game**: metal frame, dark stone, gold titles. Movable windows that stay on screen.
- **No taint**: item buttons use the game's own secure template, and nothing protected runs in combat.

## Screenshots

![One bag or categories, one click to switch](gallery/br-2-two-views.png)

![Search bags and bank at once](gallery/br-3-search.png)

![What to sell: auction house, vendor, disenchant](gallery/br-4-what-to-sell.png)

![Quest items: keep or toss](gallery/br-5-quest-items.png)

![Lock, sort, tracking bar and free space](gallery/br-6-lock-sort-track.png)

## Installation

1. Download the zip from [CurseForge](https://www.curseforge.com/wow/addons/bag-rat-all-in-one-bags-bank-sort-forever) or from the [latest release](https://github.com/Blaeste/BagRat/releases/latest).
2. Extract the `BagRat` folder into `World of Warcraft/_forever_/Interface/AddOns/`.
3. Restart the game, then press `B`.

## Commands

| Command | Description |
| --- | --- |
| `/bagrat` or `/br` | Open / close your bags |
| `/bagrat options` | Settings |
| `/bagrat sort`, `sort bank`, `sort guild` | Sort your bags, your bank or the guild bank tab |
| `/bagrat stats` | Layout timings (to check nothing is slow) |
| `/bagrat reset` | Window positions and scale back to default |
| `/bagrat reset locks` | Remove every lock |

## Known limits

- Version 0.4.0 shows the character you are playing. Your other characters' bags and bank, and item counts in the tooltip, come in V2 (Bag Rat already saves the data for them).
- The guild bank is brand new and has not been tested in a live guild yet: please report any issue.
- Dragging an item onto the merchant window sells it without a question, only right-click is covered.
- If Bagnon or another bag addon is enabled, Bag Rat leaves it your bags, bank and guild bank. Open Bag Rat with `/br`, or disable the other addon.
- Account bank and buying bank tabs are not handled yet: use the game's bank for those.

## Privacy

Everything stays on your computer. Bag Rat sends nothing over the network, never talks in chat or to other players, and only saves its settings, your locks and a copy of your own bags.

## More addons from the same author

- [MiniDock](https://github.com/Blaeste/MiniDock): every minimap button in one clean dock.
- [AuraGrid](https://github.com/Blaeste/AuraGrid): movable buff and debuff frames.
- [MiniMeter](https://github.com/Blaeste/MiniMeter): lightweight damage and healing meter built on the game's own meter.
- [Do I Get Scammed?](https://github.com/Blaeste/DoIGetScammed): loot roll window, every Need, Greed and Pass in one place.
- [RateMe](https://github.com/Blaeste/RateMe): player notes and blacklist.
- [Fly & Forge](https://github.com/Blaeste/FlyAndForge): idle garrison game while you fly, ride or queue.
- [Not My Aggro](https://github.com/Blaeste/NotMyAggro): your threat on every enemy nameplate.
- [Hammer & Dust](https://github.com/Blaeste/HammerAndDust): vendor, auction house or disenchant, every tooltip tells you which pays more.

## License

MIT, see [LICENSE](LICENSE).
