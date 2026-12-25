# 提肛（tigang）

> GitHub 仓库：<https://github.com/connorjam/tigang>  
> 最新发布：<https://github.com/connorjam/tigang/releases/latest>

一个给《魔兽世界》正式服（`_retail_`）和《魔兽世界：无限》（WoW Forever，`_forever_`）使用的小插件：每隔一段时间，在聊天频道里提醒你不要忘记提肛。同一个压缩包同时支持两个客户端。

默认行为：

- 每 **30 分钟** 提醒一次
- 提醒内容：**你已经半个小时没有提肛了**
- 发送到：**小队频道**

这三个参数都可以在游戏内修改，另外还支持暂停、立即测试、恢复默认、自定义频道和密语目标。

## 安装

1. 关闭游戏。
2. 按你玩的客户端，把压缩包里的 `tigang` 文件夹解压到：

   - **正式服（`_retail_`）**

     ```text
     World of Warcraft\_retail_\Interface\AddOns\tigang
     ```

   - **魔兽世界：无限（`_forever_`）**

     ```text
     World of Warcraft\_forever_\Interface\AddOns\tigang
     ```

   不用复制两份；同一个包里的清单同时声明了正式服和无限服的 Interface 与 GameType。

   放好后文件结构应为：

   ```text
   AddOns\
     tigang\
       tigang.toc
       Core.lua
       Options.lua
   ```

   注意不要出现 `AddOns\tigang\tigang\tigang.toc` 这种多套一层的结构。

3. 启动游戏，在角色选择界面的“插件”列表里启用“提肛”，或者进入游戏后输入 `/tigang`。

> 如果使用的是早期无限测试客户端，插件目录可能是 `_classic_beta_`；以当前客户端实际生成的 `Interface\AddOns` 目录为准。

## 使用

输入 `/tigang` 或 `/tg`（也可以输入 `/提肛`）打开设置面板。

面板内可以：

- 修改提醒间隔（分钟，支持小数）
- 修改提醒文案
- 左键/右键切换发送频道
- 设置自定义频道名或密语玩家名
- 暂停/开启提醒、立即测试、恢复默认

修改后自动保存到 `WTF/Account/.../SavedVariables/tigang.lua`，不需要额外点保存。

## 聊天命令

| 命令 | 作用 |
| --- | --- |
| `/tigang` | 打开或关闭设置面板 |
| `/tigang on` / `/tigang off` | 开启 / 暂停提醒 |
| `/tigang interval 30` | 间隔设为 30 分钟；支持 `0.5` 这类小数 |
| `/tigang msg 你已经半个小时没有提肛了` | 修改提醒内容 |
| `/tigang channel party` | 设置发送频道 |
| `/tigang target 世界频道` | 设置自定义频道名，或密语目标 |
| `/tigang now` | 立即发送一条测试消息 |
| `/tigang reset` | 重置倒计时 |
| `/tigang status` | 查看当前状态 |
| `/tigang defaults` | 恢复默认设置 |
| `/tigang help` | 查看帮助 |

可用频道：

- `party` / 小队
- `raid` / 团队
- `instance` / 副本
- `guild` / 公会
- `officer` / 官员
- `say` / 说
- `yell` / 大喊
- `channel` / 自定义频道
- `whisper` / 密语

示例：

```text
/tigang channel channel 世界频道
/tigang target 世界频道
/tigang channel whisper 张三
/tigang target 张三
```

## 文案占位符

提醒内容支持以下占位符，发送时会自动替换：

| 占位符 | 示例结果（间隔 30 分钟） |
| --- | --- |
| `{minutes}` | `30` |
| `{seconds}` | `1800` |
| `{interval}` | `30 分钟` |

例如：

```text
/tigang msg 你已经{minutes}分钟没有提肛了
```

默认文案会随间隔自动调整；一旦你手动改过文案，就不再自动覆盖。若想重新使用自动文案，执行 `/tigang defaults`。

## 重要说明：现代客户端的聊天限制

正式服 Midnight 与《魔兽世界：无限》都使用现代客户端接口并带有聊天限制：

- 小队频道需要先组队；单人时会跳过本次提醒，并在第一次遇到时给出提示。
- 在副本、首领战、大秘境、PvP 等聊天锁定期间，插件不能代替玩家发送聊天消息。插件会把到点的提醒排队，等限制解除后自动补发。
- `说`、`大喊`和自定义频道在户外自动发送可能需要“硬件事件”，可能被客户端拒绝；这是客户端限制，不是插件能绕过的。建议优先使用小队、团队或公会频道。
- 公会频道的延迟消息在某些客户端版本上也可能被系统判定为 taint 而拦截；如果遇到，请改用小队/团队频道。
- 插件不会、也不能绕过客户端的战斗和聊天安全限制。

## 兼容性

- **WoW 正式服**（`_retail_`）：Midnight **12.1.7**，Interface **120107**
- **WoW Forever / 魔兽世界：无限**（`_forever_`）：**1.60.1**，Interface **16001**
- 不适用于经典旧世、TBC、WLK 等旧版客户端；那些客户端需要不同的 Interface 编号和 API。
- 插件不依赖 Ace3、LibStub 等第三方库，只使用客户端原生 Frame API。

> 如果客户端更新后插件显示“过期”，用 `/run print(select(4, GetBuildInfo()))` 查出新的 Interface 编号，补进 `tigang.toc` 的 `## Interface` 一行即可（可以保留多个编号）。如果补丁还改动了 API，仍需重新验证。其他私服或旧客户端不在当前兼容范围内。

## 开发与测试

- 两个 Lua 文件已通过 Lua 5.1 语法解析检查。
- 使用 WoW API mock 做了逻辑测试：默认计时、频道切换、暂停/恢复、聊天锁定排队、自定义频道/密语、设置面板控件交互，以及正式服/无限两种客户端提示。
- 尚未在真实游戏客户端中实机点击验证；首次进入游戏后建议先用 `/tigang now` 测试一次。

## 免责声明

这是一个娱乐性质的小插件，请根据所在服务器规则使用。自动发送聊天消息可能受到服务器或客户端限制。
