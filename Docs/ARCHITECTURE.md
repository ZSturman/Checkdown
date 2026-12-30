# Architecture

One Swift package holds all the logic and screens. Each app is a few lines that open it.

```
Apps/iOS, Apps/Mac          the two apps
Packages/CheckdownCore
  PokerKit                  cards, hand values, the table simulator, TableSnapshot
  DecisionKit               TableSnapshot in, Decision out. Knows nothing about screens or services
  SessionKit                the session loop, limits, action checks, stop, recovery, log, report, allowed tables
  SlumbotKit                Slumbot's published interface for bots
  TableVision               pictures in, TableSnapshot out; taps; checks that taps worked
  PracticeTable             the built-in table (a web page drawn from the simulator) and the reading check
  MirrorKit                 the iPhone Mirroring window as a screen (Mac only)
  CheckdownUI               all screens for both apps
```

## How one action happens

1. `SessionController` asks the `PokerEnvironment` to look at the table.
2. For a screen, `ScreenEnvironment` takes two pictures. Both must give the same facts.
3. `TableSnapshot.problems` rejects impossible readings, such as the same card twice.
4. The `DecisionEngine` picks an action and gives a reason.
5. `ActionValidator` makes the action legal and applies the limits.
6. `ActionPermit` is checked immediately before every tap or request. Stop Now revokes it.
7. After a tap, the screen must change. If it does not, the action counts as not accepted.

Anything unclear means wait, never guess.

## Screen reading

- **Text:** Apple Vision, on the device. Labels it garbles are tried again at two smaller sizes.
- **Cards:** white card shapes are found first. The corner rank and the suit are compared with known artwork in `cards.json`. A close second-best match counts as unreadable.
- **Cross-check:** everyone buys in for 1,000, so all chips must add up to a multiple of 1,000. The Max raise must equal your chips. This catches a misread digit.

## Where it may play

`EnvironmentInfo.authorized` is the full list, with the quoted permission, its source and the date it was checked.
A session refuses any other table. The Slumbot client contacts only the hosts in its entry and refuses redirects elsewhere.
There is deliberately no setting that adds an app or website.

## Adding a table

1. Find written permission for automated players. Add an entry to `EnvironmentInfo` with the quote, link and date.
2. **It has an interface for bots:** write a `PokerEnvironment`, using `SlumbotEnvironment` as the example.
3. **It must be read from the screen:** write a `TableReader` for its layout, build its card artwork with `CardArtworkBuilder`, and use `ScreenEnvironment` with an existing `ScreenDevice`.
4. Add accuracy tests against known deals, then a live test. Offer the table only after both pass.

## Changing the player

Write another `DecisionEngine` and pass it in `AppModel.start()`. Nothing else changes.
