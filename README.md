<p align="center"><img src="docs/icon.png" width="112" alt="价值账本图标"></p>

# 价值账本 ValueBook

**中文** | [English](README.en.md)

一个 iOS 记账 App，除了记录收支，还会算出你买的每件东西**平均每天花了多少钱**，告诉你它什么时候「用回本」了。

> 下面的截图用的都是虚构数据。

## 截图

### 首页和流水

首页看今天花了多少、本月收支、每天的支出柱状图，以及本周、本月、本年的合计。流水按天列出每一笔，标着时间和账户。

<p>
<img src="docs/screenshots/home.png" width="260" alt="首页">
<img src="docs/screenshots/flow.png" width="260" alt="流水">
</p>

### 物品和日均花费

买了东西就从流水里挑出那笔，生成一件物品。物品页顶部是所有物品加起来每天花多少，下面按大类分组，每件物品都显示日均、总花费、已用天数，以及离设定的使用年限还差多少天。

物品详情里，设了年限的画日均曲线：每付一笔钱曲线就跳一下，之后慢慢往下走。订阅这类不设年限的画每月花费柱状图，虚线是月均。配件、续费挂在物品下面，一起算进日均。

<p>
<img src="docs/screenshots/assets.png" width="260" alt="物品列表">
<img src="docs/screenshots/laptop.png" width="260" alt="物品详情：日均曲线">
<img src="docs/screenshots/ai.png" width="260" alt="订阅：每月花费">
</p>

### 账户

账户按银行卡、电子钱包、信用账户等分类列出余额，顶部是净资产。余额为 0 的账户照常显示，不想看到的可以手动隐藏。右上角进入账户管理，可以搜索、多选，批量移到别的分类、隐藏或删除，拖动调整顺序。

<p>
<img src="docs/screenshots/accounts.png" width="260" alt="账户">
<img src="docs/screenshots/manage.png" width="260" alt="账户管理">
</p>

### 统计

按月或按年看收入、支出、结余，每天的支出，以及各个分类的占比。

<p>
<img src="docs/screenshots/stats.png" width="260" alt="统计">
</p>

## 功能

- **记账**：收入、支出、转账，多账户、多币种（港币、美元等按设置里的汇率折算成人民币）
- **首页**：今日支出，本月收入与支出，本月每日支出柱状图，本周 / 本月 / 本年汇总，今日记录
- **物品**：从流水里挑一笔买入记录生成物品，配件、续费可以挂成附属账目
  - **日均花费**：每一笔钱各自除以「付款日到今天的天数」，再加起来；设了使用年限的物品，刚付的钱至少按 7 / 30 / 60 天摊（设置里选）
  - **使用年限**：想用几年就填几年，从第一笔付款起用满就提示「可以换了」，之后再加配件、续费也不会推迟
  - **大类**：自建分组（如「摄影」「家具」）把物品归到一起看合计日均，已处置的按（花费 − 卖出价）摊到今天计入；大类和组内物品都能调整顺序，大类可以收起
  - **图表**：设了年限的物品画日均曲线，订阅这类不设年限的画每月花费柱状图
  - **折旧估值**：直线 / 加速折旧，也可以手动记二手估值
- **账户**：新建账户（名称、图标、余额、币种、备注），按分类看余额和净资产；可以隐藏账户，或者不计入净资产；账户管理页可批量移动分类、隐藏、删除，拖动排序
- **统计**：按月 / 按年看分类构成和趋势
- **导入**：随手记导出的 CSV，在微信里「用其他应用打开」选价值账本就会自动导入
- **数据包**（`.vbbackup`）：整库导出备份
- **云同步**：自建的 Cloudflare Worker + D1，多台设备按记录同步

## 技术

- SwiftUI + SwiftData + Swift Charts，iOS 17+
- 工程由 [XcodeGen](https://github.com/yonaskolb/XcodeGen) 根据 `project.yml` 生成，仓库里不放 `.xcodeproj`
- 同步服务端在 `cloud/`（Cloudflare Workers + D1）

## 目录

```
ValueBook/Sources/   App 源码
cloud/               同步服务端
tools/               打包脚本
CHANGELOG.md         版本记录
```

## 编译

```bash
brew install xcodegen
cp Config/Secrets.example.xcconfig Config/Secrets.xcconfig   # 填入同步服务域名
xcodegen generate
open ValueBook.xcodeproj
```

不配 `Secrets.xcconfig` 也能编译，只是不会同步。

### 截图用的虚构数据

Debug 版加启动参数 `-demoData YES`，会往空数据库里写一套虚构的账单、账户和物品，并且关闭云同步，假数据不会传到云端。建议在单独的模拟器里用：

```bash
xcrun simctl launch <模拟器> com.lazymice.valuebook -demoData YES -open assets
```

`-open` 可以是 `accounts`、`flow`、`assets`、`stats`、`settings`，`-openAsset <物品名>` 直接打开某件物品。

## 私密配置

这些文件只在本地，不进仓库（见 `.gitignore`），仓库里只放带占位符的样例：

| 本地文件 | 内容 | 样例 |
|---|---|---|
| `Config/Secrets.xcconfig` | 同步服务域名、同步密钥（编译进 App） | `Config/Secrets.example.xcconfig` |
| `cloud/wrangler.jsonc` | D1 数据库 id | `cloud/wrangler.example.jsonc` |
| `cloud/.sync-token` | 同步密钥 | — |

## 打包发布

```bash
tools/release.sh 1.2.0   # 新版本；不带参数则只把 build 号加 1
```

脚本会依次：更新 `project.yml` 里的版本号 → Release 编译（不签名）→ 输出到 `dist/价值账本-ValueBook-v<版本>(<build>).ipa`。签名用自己的证书完成。ipa 里不带数据，但带着同步密钥（来自 `Config/Secrets.xcconfig` 的 `SYNC_TOKEN`），装好后直接从云端拉数据。**ipa 只给自己装，不要外传或上传到 Release**，拿到它就能读写云端数据。

发布后：

```bash
git commit -am "Release v1.2.0" && git tag v1.2.0 && git push --follow-tags
```

> 导出的数据包里含有个人账单数据，不要上传到公开的地方。

## 云同步部署

```bash
cd cloud
cp wrangler.example.jsonc wrangler.jsonc   # 填入 D1 数据库 id
wrangler d1 execute valuebook-sync --remote --file schema.sql
wrangler secret put SYNC_TOKEN
wrangler deploy
```

然后把同一个 token 写进 `Config/Secrets.xcconfig` 的 `SYNC_TOKEN`，编译时会打进 App。设置页里不再显示同步选项，改了数据几秒后自动上传，打开 App 时拉取别的设备的修改。
