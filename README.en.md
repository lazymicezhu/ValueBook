<div align="center">

<img src="docs/icon.png" width="120" alt="ValueBook">

# ValueBook

An iOS bookkeeping app that tells you what each thing you own costs you per day

![iOS 17+](https://img.shields.io/badge/iOS-17%2B-000000?logo=apple&logoColor=white)
![SwiftUI](https://img.shields.io/badge/SwiftUI-SwiftData-F05138?logo=swift&logoColor=white)
![Cloudflare](https://img.shields.io/badge/Sync-Cloudflare%20Workers-F38020?logo=cloudflare&logoColor=white)

[简体中文](README.md) · **English**

</div>

<table>
  <tr>
    <td align="center"><img src="docs/screenshots/home.png" width="180" alt="Home"><br><sub>Home</sub></td>
    <td align="center"><img src="docs/screenshots/flow.png" width="180" alt="Ledger"><br><sub>Ledger</sub></td>
    <td align="center"><img src="docs/screenshots/assets.png" width="180" alt="Items"><br><sub>Items</sub></td>
    <td align="center"><img src="docs/screenshots/laptop.png" width="180" alt="Item detail"><br><sub>Item detail</sub></td>
  </tr>
  <tr>
    <td align="center"><img src="docs/screenshots/accounts.png" width="180" alt="Accounts"><br><sub>Accounts</sub></td>
    <td align="center"><img src="docs/screenshots/manage.png" width="180" alt="Account management"><br><sub>Account management</sub></td>
    <td align="center"><img src="docs/screenshots/stats.png" width="180" alt="Stats"><br><sub>Stats</sub></td>
    <td></td>
  </tr>
</table>

## How daily cost works

Each payment is spread over the days from when it was paid until today, and the results are added up.

Say a ¥12,999 laptop has been in use for 365 days: that payment costs ¥35.61 a day. On day 200 you bought a ¥299 dock, spread over 165 days, so ¥1.81 a day. The laptop's daily cost is ¥37.43, and it keeps dropping the longer you use it.

A new payment is spread over at least 7 / 30 / 60 days (set in Settings), so the daily cost doesn't spike right after a purchase. If you give an item a planned lifespan, it is marked "ready to replace" once that many years have passed since the first payment.

## Features

### Bookkeeping

- Income, expenses and transfers across multiple accounts and currencies (HKD, USD, etc. converted to CNY)
- Home: today's spending, this month's income and spending, a daily spending chart, week / month / year totals
- Stats: income, spending, balance and category shares by month or year

### Items

- Turn a purchase from the ledger into an item; accessories and renewals attached to it count toward its daily cost
- Planned lifespan: marked "ready to replace" when it's up; later accessories or renewals don't push the date back
- Groups: your own groups (e.g. "Photography", "Home") show a combined daily cost and can be reordered and collapsed; retired items count as (cost − sale price)
- Charts: items with a lifespan get a daily-cost curve; items without one, like subscriptions, get monthly spending bars
- Depreciation: straight-line or accelerated, or manual resale valuations

### Accounts

- Create accounts (name, icon, balance, currency, note) and see balances and net worth by category
- Zero-balance accounts stay visible; hide an account or leave it out of net worth
- Account management: search, multi-select, move to another category, hide or delete in bulk, drag to reorder

### Data

- Import CSV exports from Suishouji (随手记): open the file from WeChat via "Open in…" and pick ValueBook
- Export a data package (`.vbbackup`) or entries / items as CSV
- Cloud sync: a self-hosted Cloudflare Worker + D1 backend that syncs record by record across devices

## Getting started

You need Xcode 15 or later and [XcodeGen](https://github.com/yonaskolb/XcodeGen). The `.xcodeproj` isn't checked in; it's generated from `project.yml`.

```bash
brew install xcodegen
cp Config/Secrets.example.xcconfig Config/Secrets.xcconfig   # fill in the sync host and token
xcodegen generate
open ValueBook.xcodeproj
```

It builds and runs without `Secrets.xcconfig`; it just won't sync.

## Cloud sync (optional)

The server lives in `cloud/` and runs on Cloudflare Workers + D1:

```bash
cd cloud
cp wrangler.example.jsonc wrangler.jsonc   # fill in the D1 database id
wrangler d1 execute valuebook-sync --remote --file schema.sql
wrangler secret put SYNC_TOKEN
wrangler deploy
```

Put the same token in `SYNC_TOKEN` in `Config/Secrets.xcconfig` so it's built into the app. There's nothing to set up in the app: changes upload a few seconds after you make them, and opening the app pulls changes from other devices.

## Development

### Layout

```
ValueBook/Sources/   app source (SwiftUI + SwiftData + Swift Charts)
cloud/               sync server
tools/               packaging script
CHANGELOG.md         release notes
```

### Private config

These files stay local and are git-ignored; the repo only has examples with placeholders:

| Local file | Contents | Example |
|---|---|---|
| `Config/Secrets.xcconfig` | sync host and sync token (built into the app) | `Config/Secrets.example.xcconfig` |
| `cloud/wrangler.jsonc` | D1 database id | `cloud/wrangler.example.jsonc` |
| `cloud/.sync-token` | sync token | — |

### Demo data

In a Debug build, the launch argument `-demoData YES` fills an empty database with sample entries, accounts and items, and turns cloud sync off. Use a separate simulator for it:

```bash
xcrun simctl launch <simulator> com.lazymice.valuebook -demoData YES -open assets
```

`-open` takes `accounts`, `flow`, `assets`, `stats` or `settings`; `-openAsset <item name>` opens an item directly.

### Packaging

```bash
tools/release.sh 1.5.0   # new version; with no argument it only bumps the build number
```

The script updates the version in `project.yml`, does an unsigned Release build and writes `dist/价值账本-ValueBook-v<version>(<build>).ipa`. Sign it with your own certificate.

> [!WARNING]
> The ipa contains the sync token and pulls your data from the server once installed. Install it only on your own devices; don't share it or upload it to a GitHub Release. Exported data packages contain personal ledger data, so keep them out of public places too.

## Changelog

See [CHANGELOG.md](CHANGELOG.md).
