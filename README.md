# BAR on a Mac

An unofficial way to play [Beyond All Reason](https://www.beyondallreason.info) on Macs with an Apple chip. The BAR team doesn't make or support it, so please don't send them bug reports about it.

**[Download BAR for Mac](https://github.com/WawasCode/BAR-Metal/releases/latest/download/BAR-for-Mac.dmg)**

It is 12 MB and needs macOS 26 or newer and 5 GB of free space.

BAR has no official Mac version, because it needs OpenGL 4.3 and Apple stopped at 4.1. This uses [tomjn's Mac build](https://hub.coilbox.org/engines/2026.09.03/arm64-macos) of BAR's engine, which translates the game's OpenGL drawing to Metal. It comes from the draft pull request [RecoilEngine#3271](https://github.com/beyond-all-reason/RecoilEngine/pull/3271). The game and the lobby are BAR's own files.

## Install

1. Open the download and double-click the icon.
2. macOS stops the app the first time, because signing it properly takes a paid Apple developer account. Click Done, open System Settings > Privacy & Security, scroll down and click Open Anyway.
3. The app copies itself to Applications, downloads 2.1 GB from BAR's servers and starts BAR.

After that, open it from Applications. Every start updates the game, the lobby, the engine and the app's own script. When BAR moves to a new engine, the app installs tomjn's Mac build of it. If a server is down, BAR starts with what is already there.

Online matches work too. If your Mac goes out of sync with the other players, [here is what to do](#if-something-goes-wrong).

To remove BAR, delete the app and the folder `~/Library/Application Support/BAR-Metal`.

## LAN party

One Mac can host for friends on Windows, Linux and Mac. The host needs the script [`bar`](bar) and Apple's command line tools (`xcode-select --install`).

Before the party:

- Windows and Linux friends start their normal BAR once, so it updates.
- Mac friends install the app and start it once.
- The host runs `./bar status`. If BAR moved to an engine that has no Mac build yet, Mac and PC players can't play together.

At the party:

1. The host runs `./bar host`. It asks for everyone's names, the AI opponents and the map, and opens a folder with three files.
2. Send each friend the file for their system. They run it and pick their name:

   | System | File | How to run it |
   |---|---|---|
   | Windows | `join-windows.bat` | double-click it. If Windows warns about it, choose More info, then Run anyway |
   | Linux | `join-linux.sh` | `bash join-linux.sh` |
   | Mac | `join-mac.barmatch` | double-click it (needs the app). If macOS asks about devices on the local network, click Allow |

3. Wait until all friends are in, then pick a start position and press Ready. After 30 seconds the match no longer waits for friends who haven't joined yet.

The files are for that one match. Run `./bar host` again for the next one and send the new files.

## If something goes wrong

- **A friend can't connect.** Everyone has to be on the same network with VPNs off. If the hosting Mac asks whether `spring` may accept incoming connections, or whether your terminal may find devices on the local network, click Allow. Mac friends can check System Settings > Privacy & Security > Local Network.
- **A friend drops out.** They run the same file again. Their game catches up with the match by itself.
- **The hosting Mac crashes.** The match is over for everyone. Run `./bar host` again. This build crashes now and then while loading.
- **The chat says `Sync error for` and your name.** Your Mac calculated something differently from everyone else (a desync), so from then on you see a different battle than they do. Everyone in the match gets the message. Tell your team, quit the match and press Rejoin in the lobby. Your Mac then recalculates the match from the start, which can fix it. If it happens again in the same match, stop giving orders and tell your team. They can vote to stop the match with `!cv stop`.
- **The picture looks soft.** Press Enter in a match and type `/set MacRenderScale 1.5`. It is sharper and costs a third to half of the frame rate. `/set MacRenderScale 1` goes back.
- **The Mac gets slow after several matches.** Quit BAR and start it again. Its memory use grows with every match.

## Change it

The script `bar` does all the work, and the app is a small window around it. `./bar play` starts BAR from the terminal, with the same game folder as the app.

`./mac-app/build` builds the installer and needs Xcode or Apple's command line tools. `./mac-app/publish` builds it and puts it up as the newest release, together with `bar`. Every installed app switches to that `bar` the next time it starts, so try it before you publish.

The installer fetches the game from BAR's servers instead of bringing it along, because BAR's licence doesn't let others pass on all of its art and sounds.
