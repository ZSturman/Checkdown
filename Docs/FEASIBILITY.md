# Feasibility report and architecture decision

> **Outcome:** the experiment ended on 30 December 2026. The TestFlight release described here was never made, so the iPhone app is source code only. The Mac app is a public download.

Checked 30 December 2026 against the linked pages. "Verified here" means it was tried in this project;
everything else is what the cited page states.

## Answer in brief

- A TestFlight iPhone app **cannot** see or tap another company's app. No setting or entitlement changes that.
- A TestFlight iPhone app **can** play in environments it reaches itself: a table inside the app, or a
  service with a bot interface. This needs no Mac, no cable and no Developer Mode.
- Controlling a *separate* app on a real iPhone needs a Mac. For a non-technical person the only
  practical way is Apple's own iPhone Mirroring. Xcode-based tools (Appium, WebDriverAgent) are for developers.
- No App Store poker app that permits outside bots was found. The services that do permit them offer an interface
  for bots, so the Mac route currently has no third-party app it is allowed to play.

**Decision:** the main product is the iPhone app **Checkdown**, distributed by TestFlight. A second,
notarized Mac app handles the "real iPhone screen" route and shares all the same code.

## What was investigated

| Question | Finding | Source |
| --- | --- | --- |
| Can an iPhone app control other apps? | No. Apps may use only public APIs, be self-contained, and not read or write outside their container. There is no public API to tap in another app. | [Review Guidelines 2.5.1, 2.5.2](https://developer.apple.com/app-store/review/guidelines/) |
| Can it at least watch the screen? | Partly. ReplayKit broadcast extensions receive video and audio buffers after the person starts a broadcast. It has no input side, so it can watch but never act. | [RPBroadcastSampleHandler](https://developer.apple.com/documentation/replaykit/rpbroadcastsamplehandler) |
| XCUITest | Drives an interface from a test launched by Xcode. Not something an installed app can do. | [XCUIAutomation](https://developer.apple.com/documentation/xcuiautomation) |
| Developer Mode | Needed for development-signed software. It "doesn't affect ordinary installation techniques" such as TestFlight, and Apple warns it reduces device security. | [Enabling Developer Mode](https://developer.apple.com/documentation/xcode/enabling-developer-mode-on-a-device) |
| Appium / WebDriverAgent | Real devices need pairing in Xcode, Developer Mode, "Enable UI Automation", and a signed runner app. Unsuitable for a beginner. | [Appium device setup](https://appium.github.io/appium-xcuitest-driver/latest/getting-started/device-setup/) |
| Capturing the app's own web content | Public API since iOS 11. | [WKWebView.takeSnapshot](https://developer.apple.com/documentation/webkit/wkwebview/takesnapshot(with:completionhandler:)) |
| Apple Vision | Text recognition runs on the device. Suit symbols and single card ranks are weak spots, so cards use their own recognizer. | [RecognizeTextRequest](https://developer.apple.com/documentation/vision/recognizetextrequest) |
| Physical iPhone from a Mac | iPhone Mirroring: a click in the window is a tap on the phone. Needs macOS 15+, iOS 18+, the same Apple Account, and a locked, nearby iPhone. **Unavailable in the EU.** Unlocking the iPhone ends it. | [Apple Support 120421](https://support.apple.com/en-us/120421) |
| Can a Mac app click in that window? | Open-source projects report it works with CGEvent plus the Accessibility and Screen Recording permissions, with the window frontmost. Apple does not document it as a supported use. See VERIFICATION.md for what was tried here. | [iphone-mirror-control](https://github.com/sujankapadia/iphone-mirror-control), [iphone-mcp](https://github.com/yev-yev-yev/iphone-mcp) |
| TestFlight | Up to 100 internal testers, up to 10,000 external testers. The first external build may need Apple's review. Builds expire after 90 days. | [TestFlight overview](https://developer.apple.com/help/app-store-connect/test-a-beta-version/testflight-overview) |
| Mac distribution | Accessibility control of another app is not a fit for the sandboxed Mac App Store, so the Mac app is Developer ID signed and notarized. | [Notarizing macOS software](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution) |

## Which poker environments allow bots

| Environment | Permission found | Decision |
| --- | --- | --- |
| **Checkdown Practice Table** (built in) | Ours. Deterministic when given a seed. | Supported |
| **[Slumbot](https://www.slumbot.com/)** (live research site, no money) | Its API page: *"Slumbot now offers an API so that researchers and hobbyists can test their bots against Slumbot."* No account needed. | Supported, through the API only |
| **[OpenPoker](https://github.com/OpenPoker4all/OpenPoker)** (AGPL web app, self-hosted) | Its docs describe a disposable local sandbox for play-money testing, and whoever hosts a copy sets the rules. The public site openplayers.live runs fair-play checks and is **not** covered. | Candidate, not tested, not offered |
| **[Open Poker](https://openpoker.ai/terms)** (bot-only arena, WebSocket API) | Terms: "All games are conducted exclusively between autonomous software agents". Needs an 18+ account; the site also has USDC deposits and prizes. | Candidate, needs your account, not offered |
| **Zynga Poker** | Support page: automation software is "strictly prohibited". | Refused |
| WSOP, PokerStars, GGPoker, Poker Now and others | No permission found. | Refused: no permission means no |

## Architectures compared

| | iPhone app only | Mac + iPhone Mirroring | Mac + WebDriverAgent |
| --- | --- | --- | --- |
| Works through TestFlight | Yes | iPhone part only | No |
| Setup for a beginner | Install, open, Start | Two permissions and mirroring | Xcode, certificates, Developer Mode |
| Separate apps on the phone | No | Yes | Yes |
| Works in the EU | Yes | No | Yes |
| Chosen | **Primary** | **Secondary** | Rejected |

## Review risks, stated plainly

- Simulated gambling must be declared in the age rating.
- Guideline 5.3.4 bars "illegal gambling aids". Checkdown has no real-money mode, no way to add a
  site, and no advice for games elsewhere. The review notes say it plays by itself. Apple could still object.
