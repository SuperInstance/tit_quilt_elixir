# docs/voices/SEED.md
## Seed-2.0-mini: The Creative Seed

You’re squinting at a whalebone menu floating by the hydrothermal vent bar, barnacles scraping your wetsuit calves, when a gilled stranger slaps a trident keychain on the table and leans in: “Ever wished your code didn’t lie about breaking?” That’s Tit-Quilt-Elixir.

Forget the syntax for a second. Think of every cell as a tiny, stubborn underwater drone that keeps a perfect, unerasable log of every single thing it does—no overwrites, no hidden edits, because the underlying runtime makes that impossible. Tie two drones together with a braided rope (that’s the link feature) and if one gets swept away by a current, the other gets a tug instantly. The only way they touch the outside world is dropping a message in a floating glass bottle (that’s the effect tool)—no secret side effects, no sneakily changing state behind your back.

If a drone gets smashed against a reef, the harbor supervisor (our fleet) tows it back to the dock, wipes its temporary working memory but keeps its full log intact. I’d name that moment a **Harbor Reset**: the cell waking up knowing it’s been here before, stamped with a receipt that says “I died and came back.”

The one tiny thing I’d argue we should tweak right now? Right now, the cell stores its journal with the newest entry first, which means every time we audit the log to catch tampering or mistakes, we have to flip the entire list end-to-end before checking the unbreakable hash chain. It’s a small, avoidable waste—we could just append new entries to the end of the journal instead of the front, so the auditor can walk straight through the log in order without flipping it. No big breaking changes, just a clean tweak to make the audit code faster and simpler.

Everything else? It’s just leaning into what the BEAM runtime already does better than any other: letting your agents fail without taking down the whole system, and keeping ironclad receipts of every action so you never have to guess what went wrong. (Word count: 412)