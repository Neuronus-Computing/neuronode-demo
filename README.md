# NeuroNode — earn from your unused internet connection
<img width="1525" height="760" alt="NeuroNode" src="https://github.com/user-attachments/assets/0871a03c-609a-4202-a5a2-8ca8e968bfdc" />

**Desktop app for sharing your internet connection with the Neuronus network and getting paid for it.**

`Flutter` · `Windows / Linux` · `Status: public UI demo` · `License: Apache 2.0`

> [!WARNING]
> **NeuroNode is not a tool for hiding online.** It is a tool for earning money by sharing your connection. If you want to browse privately, you need **[NeuroSPN](https://github.com/<!-- TODO org -->/neurospn)**.

> [!IMPORTANT]
> **This repository is a public UI snapshot.** Node sign-up, status and earnings come from local JSON files. There is no live API, no `.env` and no real network connection — the connect button only changes what you see on screen.

---

## Contents

- [What NeuroNode does](#what-neuronode-does)
- [How it fits into Neuronus](#how-it-fits-into-neuronus)
- [Node modes](#node-modes)
- [How you get paid](#how-you-get-paid)
- [You stay in control](#you-stay-in-control)
- [The app](#the-app)
- [This repository](#this-repository)
- [Getting started](#getting-started)
- [Related projects](#related-projects)

---

## What NeuroNode does

Most home and mobile internet connections sit unused most of the day. NeuroNode puts that unused capacity to work. Your computer becomes part of the Neuronus network, and you are paid for every gigabyte that passes through it.

You decide how much you share. You can pause at any moment. Your earnings, withdrawals and settings are on one simple screen.

## How it fits into Neuronus

NeuroNode is the **supply side** of the network. Operators share their connections. Three kinds of customers use them.

```mermaid
flowchart LR
  subgraph You["NeuroNode operators"]
    O1["Your computer"]
    O2["Other operators"]
  end
  subgraph Net["Neuronus network"]
    P["Node pool"]
  end
  subgraph Buyers["Who uses the network"]
    B1["NeuroSPN users<br/>private browsing"]
    B2["AI agents"]
    B3["Data companies"]
  end
  O1 --> P
  O2 --> P
  P --> B1
  P --> B2
  P --> B3
  P -. "paid per GB" .-> O1
```

Because operators are independent people, not one company, no single owner controls all the servers in the network. This is the base of NeuroSPN's privacy design.

Neuronus does not assign users to operators. In the NeuroSPN design, each user picks a country, and the user's own device picks the exact servers from the public list of nodes. So as an operator you never learn who is using your connection, and Neuronus doesn't know either.

## Node modes

| | **Exit mode** | **Relay mode** |
|---|---|---|
| Status | Available | Planned |
| What your computer does | Sends traffic to websites under your IP address | Passes encrypted traffic between two other servers |
| Your IP visits websites | Yes | Never |
| Risk of complaints about your IP | Possible | Practically none |
| What makes it valuable | Type of IP (mobile and home IPs are worth most) | Speed and uptime |
| Good for servers in a data center | Low value | Yes |
| Pay per GB | Higher, depends on IP type | Lower, one flat rate <!-- TODO: rate --> |

Where each mode sits on a NeuroSPN route:

```mermaid
flowchart LR
  U["NeuroSPN user"] --> G["Guard<br/>(relay mode)"] --> R["Relay<br/>(relay mode)"] --> E["Exit<br/>(exit mode)"] --> W["Website"]
```

In relay mode your computer never sees who sent the traffic or where it is going. It only sees encrypted packets passing between two other servers.

## How you get paid

In exit mode, you earn per GB of traffic. The rate depends on the type of IP address you share. Home and mobile addresses are worth more than data center addresses because they are what the network needs most.

| IP type | Rate per GB |
|---|---|
| Mobile | $2.00 |
| Home — US / UK / Western Europe | $1.00 |
| Home — Eastern Europe / Asia | $0.50 |
| Home — rest of the world | $0.30 |
| Data center | $0.20 |

**Uptime bonus:** +10% on all your earnings when your node is online for 95% of the month or more.

**Payout:** in NeuroCoin (NCNC), Bitcoin or Monero, sent to your Resonance wallet.

Rates are current at the time of writing. The NeuroNode page always shows the live numbers. <!-- TODO link -->

```mermaid
flowchart LR
  T["Traffic through<br/>your node"] --> M["Measured per GB<br/>for your node only"]
  M --> B["Your balance<br/>+10% uptime bonus"]
  B --> W["Withdraw"]
  W --> C1["NCNC"]
  W --> C2["Bitcoin"]
  W --> C3["Monero"]
  C1 --> RW["Your Resonance wallet"]
  C2 --> RW
  C3 --> RW
```

Traffic is measured **per node, not per user**. Your earnings show how much passed through your computer — never whose traffic it was.

## You stay in control

- **Set your limits.** Choose how much data and speed you share.
- **Pause any time.** One click stops sharing at once.
- **Blocked by default.** Some kinds of traffic never leave through your connection — including banking sites, financial services and brute-force attacks. <!-- TODO: confirm the full blocklist and where it is enforced -->
- **Encrypted traffic stays encrypted.** When a website uses HTTPS, the content travels encrypted through your node. You don't see it, and it doesn't touch your files.

## The app

Sketch of the main screen in this demo:

```text
┌──────────────────────────────────────────────────┐
│  NeuroNode                                    ⚙  │
├──────────────────────────────────────────────────┤
│                                                  │
│   ●  Sharing          Mode: Exit                 │
│                                                  │
│   ┌────────────────┐  ┌────────────────┐         │
│   │  Today         │  │  This month    │         │
│   │  1.8 GB        │  │  42.6 GB       │         │
│   │  $1.80         │  │  $42.60        │         │
│   └────────────────┘  └────────────────┘         │
│                                                  │
│   Uptime this month   ████████████░░  96%  +10%  │
│                                                  │
│   Limit    [ 100 GB / month        ▾ ]           │
│                                                  │
│   ┌──────────────┐   ┌──────────────────────┐    │
│   │    Pause     │   │   Withdraw $46.86    │    │
│   └──────────────┘   └──────────────────────┘    │
│                                                  │
└──────────────────────────────────────────────────┘
```

How the demo is wired:

```mermaid
flowchart LR
  S["Screens<br/>lib/screens"] --> W["Widgets<br/>lib/widgets"]
  S --> P["Providers<br/>Riverpod NodeNotifier"]
  P --> A["ApiService<br/>lib/services"]
  A --> M["assets/mock/*.json"]
  C["lib/core/env.dart<br/>demo constants"] --> A
```

---

## This repository

**Included:** the desktop UI (home screen, status and connect controls), state management, a stubbed service layer, and JSON fixtures that simulate sign-up and node status.

**Not included:** the networking software, sign-up against production services, traffic measurement, payouts.

## Getting started

Requirements:

- Flutter SDK 3.x (stable) with desktop support turned on — check with `flutter doctor -v`
- Windows 10 / 11 <!-- TODO: confirm whether the linux/ target builds in this demo -->

```bash
flutter pub get
flutter run -d windows
```

Release build:

```bash
flutter build windows --release
# Output: build/windows/x64/runner/Release/
```

## Architecture

| Layer | Path | What it does |
|---|---|---|
| Services | `lib/services/` | `ApiService` reads JSON from `assets/mock/` — no HTTP |
| Providers | `lib/providers/` | Riverpod `NodeNotifier` — node lifecycle |
| Screens | `lib/screens/` | Home screen |
| Widgets | `lib/widgets/` | Status and connect controls |
| Config | `lib/core/env.dart` | Fixed demo constants (no `.env`) |
| Mock data | `assets/mock/` | Sign-up and status fixtures |

## Project structure

```text
neuronode/
├── assets/mock/     JSON fixtures
├── lib/             App code (see Architecture)
├── windows/         Windows runner
├── linux/           Linux runner
├── scripts/         Build helpers
├── test/            Tests
└── pubspec.yaml
```

## Related projects

- **[NeuroSPN](https://github.com/<!-- TODO org -->/neurospn)** — the private network that NeuroNode supplies
- **[Neuronus Computing](https://github.com/<!-- TODO org -->)** — the full ecosystem

## Security

Found a security issue? Please report it privately to <!-- TODO: security contact --> instead of opening a public issue.

## License

Licensed under the **Apache License, Version 2.0**. See [LICENSE](LICENSE) for the full text.

Copyright © 2026 Neuronus Computing.

You may use, copy, change and share this code, including for commercial use, under the terms of the license.

**Names and logos are not included.** "Neuronus", "NeuroNode", "NeuroSPN" and their logos are trademarks of Neuronus Computing. The license does not give permission to use them (section 6 of the license). If you publish a modified version, give it a different name and logo.
