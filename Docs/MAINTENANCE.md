# Maintenance and updates

> **Stopped on 30 December 2026.** This describes a release that was planned and never made. There is no TestFlight build. See the [README](../README.md).

## Release a new version

1. In `project.yml`, raise `CURRENT_PROJECT_VERSION` (every upload) and `MARKETING_VERSION` (when people should notice).
2. Run `Tools/test-core.sh`, then `Tools/test-ios.sh Simulator "platform=iOS Simulator,name=iPhone 17 Pro"`.
3. iPhone: `Tools/release-ios.sh` uploads to App Store Connect. Then follow TESTFLIGHT.md to give it to testers.
4. Mac: `Tools/release-mac.sh` builds, notarizes and saves `release/Checkdown-for-Mac-<version>.zip`.
5. If screens changed, replace the pictures in `Docs/guide` and run `Tools/build-guide.py`.

## Regular checks

| When | What |
| --- | --- |
| Every 80 days | Upload a new TestFlight build. Old ones stop after 90 days. |
| Every 3 months | Read Slumbot's API page again. If the permission is gone, remove its entry. Update the date in `EnvironmentInfo`. |
| After each iOS or macOS release | Run all tests. On the Mac, play one mirrored session. |

## Test on a real iPhone

The tests take over the iPhone for about 5 minutes. Ask its owner, unlock it, put it down, then run
`PHONE_IS_FREE=1 Tools/test-ios.sh Physical "platform=iOS,id=<device>"`. Find the device ID with `xcrun devicectl list devices`.

## Common changes

- **The Practice Table's cards look different:** run `CHECKDOWN_BUILD_ARTWORK=1 Tools/test-core.sh --filter ArtworkBuilder`, then the recognition tests.
- **Test against the real Slumbot:** `CHECKDOWN_LIVE_HANDS=10 Tools/test-core.sh --filter SlumbotLiveTests`. Keep it small; it is someone's free server.
- **Long run:** `Tools/endurance.sh 150`
- **A person sends a report:** it lists each decision, warning and count. "Actions not accepted" points to taps, "Screens it could not read" to recognition, "Reconnected" to the network.
