# Known limitations

## Set by Apple

- An iPhone app cannot see or control other apps. Checkdown for iPhone plays only inside itself or through a service's bot interface.
- It plays only while it is open on the screen. Leaving the app pauses the session.
- TestFlight builds stop working after 90 days.
- iPhone Mirroring is not offered in the European Union. It needs a Mac with macOS 15 or later, the same Apple Account on both devices, and a locked iPhone nearby.
- Clicking in the iPhone Mirroring window from another app works through ordinary macOS permissions, but Apple does not document it as a supported use. An update could break it.

## Set by permission

- Supported tables: the built-in Practice Table and Slumbot. No App Store poker app that allows outside bots was found.
- OpenPoker (self-hosted) and Open Poker (openpoker.ai) allow bots but have not been tested, so they are not offered.

## Of this version

- The player is simple. It estimates its chance of winning against random hands and adds a margin for bets. It does not learn, bluff on purpose or model opponents. Expect it to lose to Slumbot over time. A short winning run is luck.
- Screen reading is made for the Practice Table's own cards and layout. Another app needs its own reader.
- On the Mac, the pointer moves and iPhone Mirroring must stay in front, so the Mac cannot be used for other work during a session.
- Slumbot is a free research site with no uptime promise. If a connection drops in the middle of a hand, that hand is given up and a new one is dealt, because Slumbot offers no way to ask for a hand in progress.
- English only.
