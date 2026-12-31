# Progress log

**Complete.** Development ended on 30 December 2026. Items marked "not done" will stay that way. The reasons are in the [README](../README.md).

## Tasks

| Area | Status | Notes |
| --- | --- | --- |
| Feasibility research | done | FEASIBILITY.md |
| Core, player, session control, limits, stop, logs | done | 56 tests |
| Slumbot connector | done | 150 live hands |
| Practice Table and screen reading | done | No misreads in 1,030 pictures, 200 of them on a real iPhone |
| iPhone app | done | All 8 tests pass in the simulator. All 8 have passed on a real iPhone, across two runs |
| Mac app for iPhone Mirroring | built | Never played through a real mirrored iPhone |
| Notarized Mac download | done | `release/Checkdown-for-Mac-1.0.zip` |
| Guide and documents | done | `release/Checkdown-Guide.html` |
| Physical iPhone tests | done | See VERIFICATION.md |
| Mirroring test | not done | Two Mac permissions, and iPhone Mirroring connected |
| TestFlight upload | not done | Package ready. App Store Connect has no app record |

## Blocked

- **OpenPoker self-hosted test.** Starting its server was blocked by Claude Code's auto mode, so it was not run.
  It would run from `External/OpenPoker`, confined by `Tools/openpoker.sb`. Optional: Slumbot already covers a real, permitted service.

## Log

- 2026-12-30: Built and tested both apps. Mac app notarized. The upload was tried: "App record with bundle identifier
  com.zacharysturman.checkdown not found".
- 2026-12-30: Ran the UI tests on the real iPhone while its owner was using it. Two failed. Tests now stop when another app is in front.
- 2026-12-30: Repeated the iPhone tests with the owner's permission. Slumbot and leaving the app now pass. Upload tried again: still no app record.
- 2026-12-30: Stopped and published. It never controlled a real poker app.
- 2026-12-30: Name "Checkdown" picked because "TablePilot" is already a poker app on the App Store.
