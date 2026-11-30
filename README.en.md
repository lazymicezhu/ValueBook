<p align="center"><img src="docs/icon.png" width="112" alt="ValueBook icon"></p>

# ValueBook 价值账本

[中文](README.md) | **English**

An iOS bookkeeping app. Besides tracking income and spending, it works out **how much each thing you bought costs you per day**, and tells you when it has "paid for itself".

The app UI is in Chinese. All screenshots below use made-up data.

## Screenshots

### Home and ledger

Home shows today's spending, this month's income and spending, a daily spending chart, and week / month / year totals. The ledger lists every entry by day, with its time and account.

<p>
<img src="docs/screenshots/home.png" width="260" alt="Home">
<img src="docs/screenshots/flow.png" width="260" alt="Ledger">
</p>

### Items and daily cost

Pick a purchase from the ledger to turn it into an item. The top of the Items page shows what all your items cost per day combined; below, items are grouped, each with its daily cost, total spent, days in use, and days left until its planned lifespan is up.

An item with a lifespan gets a daily-cost curve that jumps with each payment and then slowly falls. Subscriptions and other items without one get monthly spending bars with a dashed average line. Accessories and renewals attached to an item count toward its daily cost.

<p>
<img src="docs/screenshots/assets.png" width="260" alt="Items">
<img src="docs/screenshots/laptop.png" width="260" alt="Item detail: daily-cost curve">
<img src="docs/screenshots/ai.png" width="260" alt="Subscription: monthly spending">
</p>

### Accounts

Accounts are listed by category (bank cards, e-wallets, credit and so on) with net worth on top. Accounts with a zero balance stay visible; hide the ones you don't want to see. The management page (top right) has search and multi-select for moving accounts to another category, hiding or deleting them in bulk, and drag to reorder.

<p>
<img src="docs/screenshots/accounts.png" width="260" alt="Accounts">
<img src="docs/screenshots/manage.png" width="260" alt="Account management">
</p>

### Stats

Income, spending and balance by month or year, daily spending, and each category's share.

<p>
<img src="docs/screenshots/stats.png" width="260" alt="Stats">
</p>

## Features

- **Bookkeeping**: income, expenses and transfers across multiple accounts and currencies (HKD, USD, etc. are converted to CNY at the rates you set)
- **Home**: today's spending, this month's income and spending, a daily spending chart for the month, week / month / year totals, and today's entries
- **Items**: turn a purchase from your ledger into an item, and attach accessories or renewals to it as add-on entries
  - **Daily cost**: each payment is divided by the days since it was paid, and the results are added up; for items with a planned lifespan, a new payment is spread over at least 7 / 30 / 60 days (set in Settings)
  - **Planned lifespan**: set how many years you want to use an item; once that many years have passed since the first payment it is marked "ready to replace", and later accessories or renewals don't push the date back
  - **Groups**: your own groups (e.g. "Photography", "Furniture") show a combined daily cost; retired items count as (cost − sale price) spread up to today; groups and the items inside them can be reordered, and groups can be collapsed
  - **Charts**: items with a lifespan show a daily-cost curve; items without one, like subscriptions, show monthly spending bars
  - **Depreciation**: straight-line or accelerated, plus manual resale valuations
- **Accounts**: create accounts (name, icon, balance, currency, note) and see balances and net worth by category; hide an account or leave it out of net worth; the management page moves, hides and deletes accounts in bulk and reorders them by dragging
- **Stats**: category breakdowns and trends by month or year
- **Import**: CSV exports from Suishouji (随手记); open the file from WeChat via "Open in…" and pick ValueBook to import it
- **Data packages** (`.vbbackup`): export the whole database as a backup
- **Cloud sync**: a self-hosted Cloudflare Worker + D1 backend that syncs record by record across devices

## Tech

- SwiftUI + SwiftData + Swift Charts, iOS 17+
- The Xcode project is generated from `project.yml` with [XcodeGen](https://github.com/yonaskolb/XcodeGen); `.xcodeproj` is not checked in
- The sync server lives in `cloud/` (Cloudflare Workers + D1)

## Layout

```
ValueBook/Sources/   app source
cloud/               sync server
tools/               packaging script
CHANGELOG.md         release notes
```

## Build

```bash
brew install xcodegen
cp Config/Secrets.example.xcconfig Config/Secrets.xcconfig   # fill in the sync server host
xcodegen generate
open ValueBook.xcodeproj
```

It also builds without `Secrets.xcconfig`; it just won't sync.

### Demo data for screenshots

In a Debug build, the launch argument `-demoData YES` fills an empty database with made-up entries, accounts and items, and turns cloud sync off so the fake data never reaches the server. Use a separate simulator for it:

```bash
xcrun simctl launch <simulator> com.lazymice.valuebook -demoData YES -open assets
```

`-open` takes `accounts`, `flow`, `assets`, `stats` or `settings`; `-openAsset <item name>` opens an item directly.

## Private config

These files stay local and are git-ignored; the repo only has examples with placeholders:

| Local file | Contents | Example |
|---|---|---|
| `Config/Secrets.xcconfig` | sync server host and sync token (built into the app) | `Config/Secrets.example.xcconfig` |
| `cloud/wrangler.jsonc` | D1 database id | `cloud/wrangler.example.jsonc` |
| `cloud/.sync-token` | sync token | — |

## Release

```bash
tools/release.sh 1.2.0   # new version; with no argument it only bumps the build number
```

The script updates the version in `project.yml`, does an unsigned Release build, and writes `dist/价值账本-ValueBook-v<version>(<build>).ipa`. Sign it with your own certificate. The ipa carries no data but does contain the sync token (`SYNC_TOKEN` from `Config/Secrets.xcconfig`), so after installing it pulls the data straight from the server. **Install the ipa only on your own devices; never share it or upload it to a Release**, since anyone holding it can read and write your cloud data.

Then:

```bash
git commit -am "Release v1.2.0" && git tag v1.2.0 && git push --follow-tags
```

> Exported data packages contain personal ledger data. Don't upload them anywhere public.

## Deploying cloud sync

```bash
cd cloud
cp wrangler.example.jsonc wrangler.jsonc   # fill in the D1 database id
wrangler d1 execute valuebook-sync --remote --file schema.sql
wrangler secret put SYNC_TOKEN
wrangler deploy
```

Then put the same token in `SYNC_TOKEN` in `Config/Secrets.xcconfig` so it gets built into the app. Settings no longer shows sync options: changes upload a few seconds after you make them, and opening the app pulls changes from other devices.
