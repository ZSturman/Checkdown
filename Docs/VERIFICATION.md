# Verification report

30 December 2026, version 1.0 (1). Mac with macOS 27.3.1, Xcode 27.3. Simulators run iOS 26.5.

## Summary

| | Result | Where it ran |
| --- | --- | --- |
| Core tests | 56 of 56 pass. 2 more run only on request: the live Slumbot test (passed separately, below) and a tool that rebuilds card artwork | Mac |
| iPhone UI tests | 8 of 8 pass | **Simulator**, iPhone 17 Pro |
| Small iPhone and iPad | 3 of 3 and 5 of 5 pass | **Simulators**, iPhone SE (3rd gen), iPad Pro 13-inch |
| Live play at Slumbot | 150 hands, 500 actions, no errors | Mac, real service, from an automated test |
| Practice Table on a Mac | 12 hands, 23 actions, none rejected | Mac, from an automated test |
| Long session | 150 hands, 27 minutes, no errors | **Simulator** |
| Mac app accepted by Gatekeeper | Yes, notarized | Mac |
| Public Mac download | Opens and passes the checks below | Mac, 31 December 2026 |
| A full session inside the Mac app | **Not recorded** | |
| App installs on a real iPhone | Yes | **Real** iPhone 16 Pro Max |
| iPhone UI tests on a real iPhone | **All 8 have passed, across two runs** | **Real** iPhone 16 Pro Max, iOS 27.3.1 |
| Mac plays through iPhone Mirroring | **Not tested** | Needs two permissions and the iPhone |
| TestFlight upload | **Not done** | The project stopped first |

## Closing check of the public release

31 December 2026, on the ZIP downloaded from GitHub, not a local build.

- The checksum matches the release: `e639471b59f516c1812316c6648ec86c519f338dfe6c1e679b79dc7ba66b3e0d`.
- The signature is valid, the notarization ticket is attached, and Gatekeeper accepts it with the download flag set.
- It opens on Apple silicon. The Intel version opens through Rosetta, and was not tried on an Intel Mac. It asks for no special entitlements.
- It opened and showed the Play screen.

The source was tested from a fresh copy of the repository. The first try failed because the test scripts expected a `build` folder. That is fixed, and the 56 core tests then passed. All 8 iPhone UI tests passed in an iPhone 17 Pro Max simulator. Its reading check got 99 of 100 tables right, refused one as unreadable and misread none. No app code changed after version 1.0. Release 1.0.1 adds the license and these corrections to the source, and carries the same Mac app, version 1.0.

## Real iPhone

The app was the same in both runs on 30 December. No single run passed all 8 tests.

| Run | Passed | Did not pass |
| --- | --- | --- |
| 1, iPhone in use by its owner | 6 | Slumbot session, and leaving the app and coming back |
| 2, iPhone free | 7, including both of those | The accessibility check. The Mac lost its connection to the iPhone before the check began. It passed in run 1 |

Proven on the real iPhone: the introduction, a five-hand session at the Practice Table, a five-hand session at the real Slumbot, Stop Now, pausing when the app is left and continuing afterwards, Help, opening the table to play by hand, and reading 100 of 100 tables correctly in each run (about 260 ms each).

In run 1 another app was in front when the test tapped Start, so one tap probably landed there. The owner should have been asked first.
The tests now stop at once when another app comes to the front, skip the rest, and record nothing automatically. This was checked in the simulator by opening Safari during a run. A tap already on its way when someone switches apps can still land in the other app, so the iPhone must be put down during a run.

Not tried on a real iPhone: a long session, and a build installed from TestFlight.

## Screen-reading accuracy

Each picture was compared with what the game had really dealt: cards, pot, chips, bets, raise limits and players left.

| Test | Pictures | Wrong | Refused as unreadable |
| --- | --- | --- | --- |
| 3 screen sizes, 1 to 5 opponents (Mac) | 210 | 0 | 0 |
| The same, heavily compressed or shrunk (Mac) | 420 | 0 | 0 to 3, depending on the run |
| All 52 cards at two sizes (Mac) | 104 cards | 0 | 0 |
| iPhone 17 Pro simulator | 100 | 0 | 0 |
| iPhone SE simulator | 100 | 0 | 0 |
| **Real iPhone 16 Pro Max**, two runs of 100 | 200 | 0 | 0 |

A refused picture causes a wait, never a tap. One reading took 0.26 seconds on the real iPhone, and 0.6 to 1.1 seconds in a simulator. All with debug builds.

## Real services

**Slumbot** is the only outside service tested. It permits bots in writing (see FEASIBILITY.md). 150 hands were played from the Mac, 5 on the real iPhone, and 5 more in each simulator UI run.
There were no lost connections, rejected actions or unreadable answers. The result was +7,750 chips. An earlier 10-hand run lost 16,800. Both are far too few hands to say anything about skill.

No other app or service has been tested, and none is claimed to work.

## Failures that were tested

| Situation | Evidence |
| --- | --- |
| Lost connection, server errors, nonsense answers | Session continues with a new hand. After five retries it stops with instructions |
| Leaving the app in the middle of a session | Pauses, then continues (simulator and real iPhone) |
| Unknown or partly covered screen | No taps, then stops with instructions |
| The system closes the table's web page | It reloads with the same hand |
| Stop Now during an action | The action is not sent |
| Buttons that do not respond | Looks again, stops after five in a row |
| 10,000 scripted hands with random faults | Finishes, log stays within its limit |

## Problems found and fixed on the way

- Vision read a lone "0" as the letter "O". Fixed, with a check that all chips add up.
- With five opponents on a small screen, cards overlapped. The table now scales as a whole.
- A failure arriving just after Stop Now could replace "You stopped the session". Fixed, with a test.
- A disk image for the Mac app would not have passed Gatekeeper, so the app ships as a ZIP.

## Evidence

- Pictures from the simulator: `Docs/evidence/simulator/`
- Slumbot log, last 500 entries: `Docs/evidence/slumbot-live-mac.txt`
- Long session with memory use (463 MB at the start, 283 MB at the end): `Docs/evidence/endurance-simulator.txt`
- Real iPhone results and pictures: `Docs/evidence/physical-iphone/`
- The full simulator test results were kept only on the development Mac

## Never run

The project stopped before these.

1. Mac permissions granted and iPhone mirrored: one 10-hand session from Checkdown for Mac.
2. After the app record exists: `Tools/release-ios.sh`, then install from TestFlight on a real iPhone.
