# TestFlight

> **Stopped on 30 December 2026.** This describes a release that was planned and never made. There is no TestFlight build. See the [README](../README.md).

| | |
| --- | --- |
| Name | Checkdown |
| Bundle ID | `com.zacharysturman.checkdown` |
| SKU | `checkdown-ios` |
| Category | Games (Card) |
| Price | Free, no purchases |
| Encryption | Standard HTTPS only, declared exempt in the app |
| Privacy | No data collected. See PRIVACY.md |

## 1. Create the app record (once, by the account owner)

1. Open [App Store Connect](https://appstoreconnect.apple.com/apps) and sign in.
2. Click **+**, then **New App**.
3. Choose **iOS**. Name: **Checkdown**. Language: **English (U.S.)**. Bundle ID: **com.zacharysturman.checkdown**. SKU: **checkdown-ios**. Access: **Full Access**.
4. Click **Create**. If the name is taken, use **Checkdown Poker Lab**. The name on the iPhone stays Checkdown.

## 2. Upload

Run `Tools/release-ios.sh`. Processing takes 5 to 30 minutes.

## 3. Invite the tester

1. In the app record, open **TestFlight**.
2. Next to **External Testing**, click **+** and name the group **Friends**.
3. Under **Builds**, add the newest build. Paste the texts below. Apple reviews the first build, usually within a day or two.
4. Under **Testers**, add the person's email address, or turn on **Public Link** and send them the link.
5. Send them `release/Checkdown-Guide.html`.

*Faster:* a person added under **Users and Access** in App Store Connect can be an internal tester, with no review. That also gives them access to your account, so use it only for someone you trust with it.

## Texts to paste

**Beta app description**

> Checkdown plays poker by itself with play money. Pick the built-in Practice Table or Slumbot, a free research opponent, press Start, and watch it read the table, explain each decision and act. It has no real money, no purchases and no accounts, and it cannot play in other apps.

**What to test**

> Finish the introduction, then start a session at the Practice Table and one at Slumbot. Try Stop Now, Stop after hand, and leaving the app during a session. If anything looks wrong, open Activity and share the report.

**Review notes**

> Checkdown is an automated poker player for play money. There is no real-money play, no purchases, no prizes and no sign-in.
> It plays in two places only: (1) the Practice Table, a table built into the app, where the app takes a snapshot of its own web view, recognizes the cards with Vision, and presses the buttons; (2) Slumbot, through the interface Slumbot publishes "so that researchers and hobbyists can test their bots against Slumbot" (slumbot.com, API page).
> It cannot see or control other apps, does not record the screen, and gives no advice for games elsewhere.
> To test: tap Continue twice, Finish, then Start.

**Age rating:** answer **Frequent** for Simulated Gambling and **No** for Gambling.
