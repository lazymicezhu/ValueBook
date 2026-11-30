<div align="center">

<img src="docs/icon.png" width="120" alt="价值账本">

# 价值账本

会算「每天花多少钱」的 iOS 记账 App

![iOS 17+](https://img.shields.io/badge/iOS-17%2B-000000?logo=apple&logoColor=white)
![SwiftUI](https://img.shields.io/badge/SwiftUI-SwiftData-F05138?logo=swift&logoColor=white)
![Cloudflare](https://img.shields.io/badge/Sync-Cloudflare%20Workers-F38020?logo=cloudflare&logoColor=white)

**简体中文** · [English](README.en.md)

</div>

<table>
  <tr>
    <td align="center"><img src="docs/screenshots/home.png" width="180" alt="首页"><br><sub>首页</sub></td>
    <td align="center"><img src="docs/screenshots/flow.png" width="180" alt="流水"><br><sub>流水</sub></td>
    <td align="center"><img src="docs/screenshots/assets.png" width="180" alt="物品"><br><sub>物品</sub></td>
    <td align="center"><img src="docs/screenshots/laptop.png" width="180" alt="物品详情"><br><sub>物品详情</sub></td>
  </tr>
  <tr>
    <td align="center"><img src="docs/screenshots/accounts.png" width="180" alt="账户"><br><sub>账户</sub></td>
    <td align="center"><img src="docs/screenshots/manage.png" width="180" alt="账户管理"><br><sub>账户管理</sub></td>
    <td align="center"><img src="docs/screenshots/stats.png" width="180" alt="统计"><br><sub>统计</sub></td>
    <td></td>
  </tr>
</table>

## 日均花费怎么算

每付一笔钱，都按「付款那天到今天」的天数摊开，再把各笔加起来。

比如一台 12,999 元的笔记本用了 365 天，这笔是每天 35.61 元；第 200 天花 299 元配了扩展坞，这笔摊到 165 天，每天 1.81 元。合计日均 37.43 元。东西用得越久，日均越低。

刚付的钱至少按 7 / 30 / 60 天摊（设置里选），免得买完头几天日均高得离谱。设了使用年限的物品，从第一笔付款算起用满年限就提示「可以换了」。

## 功能

### 记账

- 收入、支出、转账，多账户、多币种（港币、美元等折算成人民币）
- 首页：今日支出、本月收支、每日支出柱状图、本周 / 本月 / 本年合计
- 统计：按月或按年看收支、结余和各分类占比

### 物品

- 从流水里挑一笔买入记录生成物品，配件、续费挂在物品下面，一起算进日均
- 使用年限：到期提示「可以换了」，之后加的配件和续费不会推迟这个日子
- 大类：自建分组（如「摄影」「家居」）看合计日均，可排序、可收起；已处置的按（花费 − 卖出价）计入
- 图表：设了年限的画日均曲线，订阅这类不设年限的画每月花费柱状图
- 折旧估值：直线 / 加速折旧，也可以手动记二手估值

### 账户

- 新建账户（名称、图标、余额、币种、备注），按分类看余额和净资产
- 余额为 0 的账户照常显示；可以手动隐藏，或不计入净资产
- 账户管理：搜索、多选，批量移动分类、隐藏、删除，拖动排序

### 数据

- 导入随手记 CSV：在微信里「用其他应用打开」，选价值账本
- 导出数据包（`.vbbackup`）和账单、物品 CSV
- 云同步：自建 Cloudflare Worker + D1，多台设备按记录同步

## 快速开始

需要 Xcode 15 以上和 [XcodeGen](https://github.com/yonaskolb/XcodeGen)。仓库里不放 `.xcodeproj`，由 `project.yml` 生成。

```bash
brew install xcodegen
cp Config/Secrets.example.xcconfig Config/Secrets.xcconfig   # 填入同步服务域名和密钥
xcodegen generate
open ValueBook.xcodeproj
```

不配 `Secrets.xcconfig` 也能编译运行，只是不同步。

## 云同步（可选）

服务端在 `cloud/`，跑在 Cloudflare Workers + D1 上：

```bash
cd cloud
cp wrangler.example.jsonc wrangler.jsonc   # 填入 D1 数据库 id
wrangler d1 execute valuebook-sync --remote --file schema.sql
wrangler secret put SYNC_TOKEN
wrangler deploy
```

把同一个 token 写进 `Config/Secrets.xcconfig` 的 `SYNC_TOKEN`，编译时会打进 App。之后不用设置：改了数据几秒后自动上传，打开 App 时拉取其他设备的修改。

## 开发

### 目录结构

```
ValueBook/Sources/   App 源码（SwiftUI + SwiftData + Swift Charts）
cloud/               同步服务端
tools/               打包脚本
CHANGELOG.md         更新记录
```

### 本地私密配置

这些文件不进仓库（见 `.gitignore`），仓库里只有带占位符的样例：

| 本地文件 | 内容 | 样例 |
|---|---|---|
| `Config/Secrets.xcconfig` | 同步服务域名、同步密钥（编译进 App） | `Config/Secrets.example.xcconfig` |
| `cloud/wrangler.jsonc` | D1 数据库 id | `cloud/wrangler.example.jsonc` |
| `cloud/.sync-token` | 同步密钥 | — |

### 演示数据

Debug 版加启动参数 `-demoData YES`，会往空数据库里写一套演示用的账单、账户和物品，同时关闭云同步。建议用单独的模拟器：

```bash
xcrun simctl launch <模拟器> com.lazymice.valuebook -demoData YES -open assets
```

`-open` 可选 `accounts`、`flow`、`assets`、`stats`、`settings`；`-openAsset <物品名>` 直接打开某件物品。

### 打包

```bash
tools/release.sh 1.5.0   # 新版本；不带参数只把 build 号加 1
```

脚本会更新 `project.yml` 里的版本号，做一次不签名的 Release 编译，输出 `dist/价值账本-ValueBook-v<版本>(<build>).ipa`，再用自己的证书签名。

> [!WARNING]
> ipa 里带着同步密钥，装好后会直接从云端拉数据。只给自己装，不要外传，也不要上传到 GitHub Release。导出的数据包含个人账单，同样不要放到公开的地方。

## 更新记录

见 [CHANGELOG.md](CHANGELOG.md)。
