# DeepSeekBalanceBar

一个原生 macOS 菜单栏小工具，用来显示 DeepSeek API 账户余额。

## 功能

- 菜单栏实时显示 DeepSeek API 余额，优先显示 CNY。
- 每 1 分钟自动刷新，也可以从菜单手动刷新。
- 菜单里显示总余额、赠金余额和充值余额。
- 可在余额旁显示消耗波形，按每分钟余额下降量估算。
- 菜单栏和应用图标使用黑白量杯。
- API Key 保存在本机应用设置中，不触发 Keychain 授权弹窗。
- 不依赖第三方包。

## 运行

```bash
swift run DeepSeekBalanceBar
```

第一次运行后，点击菜单栏里的 `DS Key`，选择 `设置 API Key...`，填入 DeepSeek API Key。

## 打包成 .app

```bash
chmod +x Scripts/package_app.sh
Scripts/package_app.sh
```

脚本会生成：

```text
.build/DeepSeekBalanceBar.app
```

可以双击运行，也可以拖到 `/Applications`。这是一个菜单栏应用，不会显示 Dock 图标。

## API

余额数据来自 DeepSeek 官方接口：

```http
GET https://api.deepseek.com/user/balance
Authorization: Bearer <DEEPSEEK_API_KEY>
```

接口返回字段包括 `is_available`、`balance_infos[].total_balance`、`granted_balance` 和 `topped_up_balance`。

## 后续可加

- 消耗趋势图或每日预算提醒。
- 启动时自动登录。
- 多 API Key 切换。
