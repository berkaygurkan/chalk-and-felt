<div align="center">

# Chalk & Felt

**A small-window table games parlor: 8-ball pool, snooker and backgammon. Play against a bot, or with a friend over the internet using a 4-letter table code.**

Real 3D balls, real cushion and spin physics, a window small enough to keep in the corner of your screen while you work.

[Download for Windows](../../releases/latest) · [How to play online](#play-with-a-friend) · [Run from source](#run-from-source) · [Türkçe](#türkçe)

<img src="docs/images/eightball.png" width="420" alt="8-ball: lining up the break">&nbsp;&nbsp;<img src="docs/images/snooker.png" width="420" alt="Snooker on a 12 ft table">

</div>

---

## What's inside

| | |
|---|---|
| **8-ball** | Open table, groups, fouls, ball in hand; **call your pocket for the 8** (click a pocket). Classic ball colors: solids and stripes, each with a small ivory circle — no tiny numbers to squint at. |
| **Snooker** | 12 ft table with 6, 10 or 15 reds, the D, re-spotting, fouls and misses, free ball, frame clock. |
| **Backgammon** | Classic rules, bot opponent, real dice and checker sounds. |
| **Physics** | A deterministic, fixed-step simulation: sliding vs. rolling, side and top/back spin, cushions that take spin, rounded snooker jaws. Spin is shown exactly as the simulation computes it, with motion blur on fast-spinning balls. |
| **Bot** | Four levels: Easy, Medium, Hard, **Pro**. Hard and Pro test every candidate shot with small aiming errors, weigh the chance to pot against what a miss leaves the opponent, play position for the next ball and choose safeties and kicks when there is no good pot. |
| **Online** | Table code (no ports, no VPN), Steam invite, or direct IP on your local network. |
| **Small window** | Borderless, drag from the top bar, resize from the corner. Mouse wheel to zoom in on a shot. |

<div align="center">

<img src="docs/images/menu.png" width="300" alt="Main menu">&nbsp;<img src="docs/images/code.png" width="300" alt="Hosting a table: the table code">&nbsp;<img src="docs/images/tavla.png" width="300" alt="Backgammon">

</div>

## Controls

- **Aim:** move the mouse. **Shoot:** hold the left (or right) button, pull back, release. Further pull = harder shot.
- **Spin:** use the little ball in the top-right corner (FALSO) to set where the cue hits the cue ball.
- **Shift:** fine aim. **Mouse wheel:** zoom. **Esc:** menu.

### Practice, Power and customization

- In free practice, **U** restores the position before your last shot, including aim and spin. **R** racks the table again.
- In 8-ball or snooker, choose **Power** and a **5 / 10 / 15 second** shot clock. This is an optional timed variant. Ball placement counts toward the clock; an expired clock is a foul. In online play, the host sets and enforces the clock, and both players need a Power-capable version. Classic matches remain compatible with v0.13.4.
- Set your display name (and the second player's name for same-device play) in **Oyuncu adları**. Online names take effect on the next connection.
- Select a cue in the menu or press **C** while aiming. Maple, carbon and pearl finishes are local cosmetics; they do not change shot physics.

## Play with a friend

1. Both of you download the same version from [Releases](../../releases/latest) and unzip it.
2. One of you: **Arkadaşla oyna** (Play with a friend) → **Masa kur (kodla)** (Host table, code). A 4-letter code appears, e.g. `KX7P`.
3. The other: type the code into the box and press **Katıl** (Join). The game starts right away.

> The game's menus are in Turkish for now; English is on the list.

No port forwarding, no VPN. Both games connect out to a tiny relay server (a Cloudflare Worker in [`relay/`](relay/)) that forwards the shots between you.
Only the shot is sent; both computers simulate the same result, and the host's computer has the final word.

Other ways: **Steam** (host a Steam lobby and invite a friend from your Steam friends list) or **IP** (same network, or with UDP port 24566 open).

## Install

Windows: download `ChalkAndFelt-Windows.zip` from [Releases](../../releases/latest), unzip, run `ChalkAndFelt.exe`.
The exe isn't code-signed, so Windows SmartScreen may warn the first time: **More info → Run anyway**.
macOS and Linux builds are in the same release (macOS build is not notarized: right-click → Open).

## Run from source

1. Install [Godot 4.7](https://godotengine.org/) (standard build).
2. Open `project.godot` and press Play. Steam features need Steam running; everything else works without it.
3. Tests (headless): `godot --headless --path . --script res://tools/test_sim.gd` (physics), `test_determinism.gd`, `test_match.gd` (bot vs. bot), `test_snooker.gd`, `test_tavla.gd`, `test_rot.gd`.

**Relay server** (only if you want your own): `cd relay && npm install && npx wrangler deploy`, then put your `wss://…workers.dev` address into `RELAY_URL` in [`scripts/net.gd`](scripts/net.gd). Runs on Cloudflare's free plan.

## Credits

- Pool sound effects: "Pool And Billiards SFX Pack" by Suraj Kispotta (papapleygames), CC0.
- Dice and checker sounds: "Casino Audio" by Kenney, CC0.
- Steam integration: [GodotSteam](https://godotsteam.com/) (MIT).
- Made with [Godot Engine](https://godotengine.org/).

There is **no license** yet, which means all rights are reserved: you can read the code and run it for yourself, but please ask before redistributing.

---

## Türkçe

**Chalk & Felt**: küçük pencerede oynanan klasik masa oyunları salonu. 8 top bilardo, snooker ve tavla var. Bota karşı oynayabilir ya da 4 harflik **masa kodu** ile arkadaşınla internetten oynayabilirsin.

- **İndir:** [Releases](../../releases/latest) → `ChalkAndFelt-Windows.zip` → zip'i aç → `ChalkAndFelt.exe`. Windows uyarı verirse **Ek bilgi → Yine de çalıştır**.
- **Arkadaşla:** biriniz **Menü → Arkadaşla oyna → Masa kur (kodla)** der, ekranda çıkan kodu arkadaşına söyler. Arkadaşın kodu kutuya yazıp **Katıl**'a basar. Port açmak, VPN ya da Steam gerekmez. İkiniz de aynı sürümü kullanmalısınız.
- **Vuruş:** fareyle nişan al, tuşu basılı tut, geri çek, bırak. Sağ üstteki küçük top: falso. Tekerlek: yakınlaş.
- **8 top:** gerçek top renkleri, düz ve çizgili; siyahı atarken cebi seç (cebe tıkla). Bot: Kolay, Orta, Zor, **Pro**.
