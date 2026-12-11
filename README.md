# switch2mac —— 把 Switch 游戏装成 Mac / iPhone 原生 app

一套最小工具：拉 [nxnative](https://github.com/seedds/nxnative)、构建、签名、装到手机。
**不含任何游戏、密钥或证书** —— 那三样只能你自己准备，脚本给不了，也不该给。

---

# 一、上手前必须自己准备

下面五件事 `setup.sh` 做不了。按顺序做完，再谈构建。

## 1. 硬件

| 项 | 要求 | 为什么 |
|---|---|---|
| Mac | **Apple silicon**（M 系列），macOS 26.6+ | 游戏自己的 arm64 代码要在 Apple 芯片上原生跑 |
| iPhone | **A17 Pro 或更新**（15 Pro / 16 / 17 系列），iOS 26+ | 游戏纹理是 BC 压缩格式，老芯片的 GPU 读不了 |

Intel Mac 不行，iPhone 15 标准版及更早也不行 —— 这不是配置问题，是硬件能力。

**磁盘**：构建期间需要约 `2 × 游戏体积 + 10 GB` 的临时空间
（解包一份、打包一份、编译中间产物）。荒野之息 31GB 的原始文件要留出 ~80GB 才够。

## 2. Xcode + Metal Toolchain（一次性，约 15 分钟）

构建需要 Xcode 的 Metal 编译器和 macOS SDK，命令行工具包（CommandLineTools）不够。

**第一步：App Store 装 Xcode 27.2**（约 3.7 GB）
装完在「应用程序」里确认有 `Xcode.app`。

**第二步：接受许可 + 首次启动**（要管理员密码）

```bash
sudo xcodebuild -license accept
sudo xcodebuild -runFirstLaunch
```

**第三步：选对开发者目录**

```bash
sudo xcode-select -s /Applications/Xcode.app
xcodebuild -version          # 应输出 Xcode 27.2
```

如果你机器上还装着 CommandLineTools，不切过去的话 `xcrun metal` 会报
`unable to find utility "metal"`。

**第四步：下载 Metal Toolchain**（约 840 MB）

```bash
xcodebuild -downloadComponent MetalToolchain
xcrun -sdk macosx metal --version    # 有版本号才算成功
```

> 这一步最容易卡：没接受许可时它会说 `cannot execute tool 'metal' due to missing Metal Toolchain`，
> 实际是许可没同意。先做第二步。

**第五步（可选）：iOS 平台包**
只有要**直接构建到 iPhone**（IPA）时才需要。Xcode 27 起 iOS SDK 通常随装自带，`xcrun --sdk iphoneos --show-sdk-version` 能出号就不用管。

## 3. 游戏文件

放在 `games/<任意名字>/` 里，一个游戏一个子目录：

```
games/塞尔达-织梦岛/
├── The Legend of Zelda Links Awakening [01006bb00c6f0000][US][v0].nsp   本体
└── [UPD][v1.1.0][01006BB00C6F0800][v131072].nsz                        更新
```

支持 `.nsp` `.xci` `.nsz` `.xcz`；本体、更新、DLC 一起放进去，脚本自己挑最新的更新。
`(1G+1U)` 这种整合 XCI 也行。

**来源**：从你自己的 Switch 上 dump。这个工具不提供、也不下载任何游戏。

## 4. `keys/prod.keys`

解密游戏包用。从你自己 Switch 的 `prod.keys`（或你正在用的那个）拷过来：

```
keys/prod.keys
```

没有它，第一步解包就会失败。`dev.keys` / `title.keys` 用不上。

## 5. 签名证书（只有装 iPhone 才需要）

装到 iPhone 必须有签名。两条路：

| 方式 | 有效期 | 怎么来 |
|---|---|---|
| 免费 Apple ID | 7 天 | 不用准备证书，走 `s2m build <游戏> --free`（见下） |
| 第三方托管证书 | 看证书，常见 1 年 | 跟签名服务商买，拿到 `.p12` + `.mobileprovision` |

本脚本走第二条。把两个文件放进 `cert/`：

```
cert/随便什么名字.p12                 ← 证书（带私钥）
cert/随便什么名字.mobileprovision      ← 描述文件
```

**描述文件必须满足两条**，否则装上去也打不开：

1. **包含你这台设备的 UDID**（`ProvisionedDevices` 里有你），或者 App ID 是通配符 `TEAMID.*`
2. **带 `increased-memory-limit` 权限** —— 大游戏（荒野之息 3.8GB、卡比 4GB）没这个会被 iOS 直接杀掉。
   买之前问一句：「描述文件带 increased memory limit 吗？」

**证书密码**：`.p12` 的封装密码，卖家通常写在文件名里（`certificate_password_1.p12` → 密码 `1`）。
详见下面「证书密码是怎么找的」。

## 6. 手机端信任（每次换证书都要做一次）

装完第一次打开会提示"不受信任的开发者"。去：

```
设置 → 通用 → VPN 与设备管理 → 开发者 App → 你的证书 → 信任
```

不信任的话点图标直接闪退，跟构建无关。

---

# 二、发给别人

把 `kit/` **整个目录**（或打包好的 `switch2mac-kit.tar.gz`）发过去：

```bash
tar xzf switch2mac-kit.tar.gz -C s2m-kit
cd s2m-kit && ./setup.sh
```

**不要只发 `setup.sh`** —— 它要靠同目录的 `s2m`、`resign.sh`、`zh-ui.patch`，
缺了会立刻报错退出（有自检）。

`setup.sh` 会自动做：建目录、克隆 nxnative、打中文补丁、装 Python/Homebrew 依赖、放好 CLI。
上面第一节那六件事，全部要对方自己做。

---

# 二·五、给 AI 助手 / 自动化

如果你让 AI 代做这套流程，下面这些是它**读代码也推不出来**的，先告诉它。

## 必须由人类完成的（AI 做不了，别反复试）

| 步骤 | 为什么 |
|---|---|
| App Store 下载 Xcode | 需要点按 + Apple ID |
| 输入 `sudo` 密码 | 终端不接受管道喂密码；`sudo -S` 会挂住 |
| 把游戏/密钥/证书放进目录 | 文件在用户手里，AI 不该去找、也不该下载 |
| 手机上点「信任」证书 | 设备上的 UI 操作 |
| 手机解锁 | 锁屏时 `devicectl` 一律返回 `unavailable` |

## 三个最容易误判的现象

**① 进程列表为空 ≠ 崩溃**
`xcrun devicectl device info processes` 可能因为设备锁屏/后台返回空。
判断死活要看 `Documents/log.txt` 有没有新内容，或屏幕上有没有画面。

**② 首次启动停在设置页，不是卡死**
app 起来后先显示设置页（有「开始游戏」按钮），等用户点。
日志会停在 `launcher: N settings shown` 这类行，看起来像没进展 —— **实际是正常的**，
要等到点下按钮才会有 `front end:` / `present` / `frame` 的输出。

**③ `devicectl` 的 `unavailable` 几乎总是物理问题**
手机没插、线是纯充电线、插在扩展坞上、或者锁屏了。不是软件错误。

## 推荐的验收顺序

```bash
./s2m doctor                      # 1. 环境全绿再往下
./s2m build <游戏>                # 2. 看最后一行是 "done: ...ipa"
./s2m install <游戏>              # 3. 看 "App installed" 和无报错
xcrun devicectl device process launch --device <UDID> <bundle id>
# 4. 拉日志确认：xcrun devicectl device copy from \
#      --domain-type appDataContainer --domain-identifier <bundle id> \
#      --source Documents/log.txt --destination /tmp/log.txt
```

日志路径：

| 日志 | 位置 |
|---|---|
| 构建过程 | `games/<游戏>/<TITLEID>_build/logs/`（每步一个文件 + `[RED]` 行） |
| app 运行 | 手机上 app 容器里的 `Documents/log.txt` |

## `--free` 模式的额外注意

- 它会**修改 `src/` 之外的东西**：在 `<root>/` 下生成 `NxNative.xcworkspace`，产物在
  `games/<游戏>/<TITLEID>_build/xcode-derived-data/`
- 免费签名不需要 `cert/`，但**需要联网**和 Xcode 账号；离线环境请走证书路线
- 每台新设备第一次都要在手机上点一次「信任」

## AI 自己写脚本时容易踩的两个坑

1. **`.p12` 的加密格式**：macOS 的 `security import` 读不了 AES-256/SHA256 的 PKCS12，
   报 `MAC verification failed (wrong password?)` —— 密码明明是对的。先用 openssl 转成
   3DES/SHA1 再导入（`resign.sh` 里已经做了，不要自己重写这段）。
2. **不要改 app 的 bundle id**：iOS 校验的是 `application-identifier` 权限，不是 bundle id。
   多个游戏用同一张证书时，各自保留自己的 id 才能共存；改成一个 id 会互相覆盖。

---

# 三、三步开始

```bash
./setup.sh                    # 建目录 + 拉源码 + 装依赖（默认装到 ~/switch2mac）
cd ~/switch2mac

# 把第一节的东西放进去：
#   games/<游戏名>/   keys/prod.keys   cert/*.p12  cert/*.mobileprovision

./s2m doctor                  # 检查还差什么，缺什么它会说
./s2m                         # 菜单：选游戏 → 选做什么
```

## 命令

| 命令 | 作用 |
|---|---|
| `s2m` | 交互菜单 |
| `s2m list` | 列出 `games/` 里的游戏和已构建的包 |
| `s2m doctor` | 检查工具链、依赖、密钥、证书、设备 |
| `s2m build <游戏>` | 构建 iPhone IPA |
| `s2m build <游戏> --mac` | 构建 Mac app |
| `s2m build <游戏> --free` | 用免费 Apple ID 签名（7 天，不需要 `cert/`） |
| `s2m install <游戏>` | 签名 + 装到已连接的 iPhone |
| `s2m run <游戏>` | 构建 + 签名 + 安装 + 启动 |
| `s2m help` | 完整帮助（含示例和环境变量） |

`<游戏>` 可以写目录名，也可以写 `s2m list` 里的编号。

---

# 四、它做了什么

**构建**：`src/scripts/build_ipa_from_nsp.py`

```
游戏包 → 解包 ExeFS/RomFS → 重写游戏代码 → 拆 shader → 编译 Metal
      → 链接宿主 → 打包 .ipa 或 .app
```

首次 15–60 分钟（看游戏大小和 shader 数量），同一份输入再构建会复用缓存，几分钟甚至几十秒。
产物落在游戏自己的目录里。

**中文界面**：`setup.sh` 会给 `src/` 打 `zh-ui.patch`，把启动页、齿轮菜单、
设置项标签和说明翻成中文（游戏内部文字另由「游戏语言」决定）。不想中文就加 `--no-zh`。
上游源码改动导致补丁打不上时，会警告并保持英文，不影响构建。

**签名**：`resign.sh`

```
解包 IPA → 取描述文件的 entitlements → codesign（你的 p12）
        → 塞回 embedded.mobileprovision → devicectl 装进手机
```

不联网、不上传任何东西，证书只在临时钥匙串里用一次，用完销毁。

**一张证书能签多个游戏** —— iOS 校验的是 app 的 `application-identifier` 权限，
不是 bundle id，所以各游戏保留自己的 id，互不覆盖。

会失效的三种情况：描述文件到期、证书被苹果吊销（托管证书的固有风险）、删掉 app。

## 免费 7 天签名（`--free`）

一个证书文件都没有时的路子：让 Xcode 用你登录的 Apple ID 现场签。

```bash
./s2m build 1 --free
```

它做的事：

```
1. 从 Xcode 的 Accounts 读出团队 ID
2. --prepare-xcode 生成工程（bundle id 自动取 com.<teamid>.<titleid>）
3. xcodebuild -allowProvisioningUpdates
   → 向 Apple 申请证书、登记这台设备、生成描述文件
4. devicectl 装到手机并启动
```

**前提**（缺一个都会停在对应那步）：

- `Xcode → Settings → Accounts` 里登录了 Apple ID
- 手机连着、已解锁、已信任电脑
- **能联网** —— 这条路要问 Apple 服务器要证书，离线签不了

**限制**（免费开发者账号的规矩，不是工具的）：

| 限制 | 数值 |
|---|---|
| 有效期 | **7 天**，续期就是重跑同一条命令 |
| 同时安装 | 最多 **3 个**免费签名的 app |
| App ID | 每周最多 **10 个** |
| 设备 | 每台都要单独登记（Xcode 自动做） |

**和证书路线的区别**：

| | `--free` | `cert/` 里的证书 |
|---|---|---|
| 准备文件 | 不用 | p12 + mobileprovision |
| 联网 | 要 | 不要 |
| 有效期 | 7 天 | 看证书（常见 1 年） |
| 多个游戏共存 | 受配额限制 | 不限 |
| 安装装置 | 描述文件跟着账号 | 描述文件跟着证书 |

**什么时候用哪条**：

- 只是想试一下某个游戏能不能跑 → `--free`，省事
- 长期玩、装好几个游戏 → 买证书，走默认路线

## 证书密码是怎么找的

`.p12` 是 PKCS#12 密钥容器，标准要求用一个密码封住里面的私钥。
它只是解开 p12 用的，**不是 Apple ID 密码，也不是设备密码**。

`s2m` 的查找顺序：

1. `S2M_CERT_PASSWORD` 环境变量
2. macOS 钥匙串里上次记住的（服务名 `s2m-cert`，按 p12 路径存）
3. 文件名规律：`certificate_password_1.p12` → `1`
4. `cert/` 下说明文件里的 `password: xxx` 行
5. 都没有才问你 —— 输对了会问要不要记住到钥匙串

密码只用来解 p12，**不会写到任何明文文件里**。

---

# 五、游戏相关的坑

- **黑边**：Switch 是 16:9，手机屏幕更高，左右必然留黑。只有 profile 里带
  `screen_aspect` 的游戏（荒野之息、动物森友会）能渲染更高的画面，其余改不了。
  `Custom viewport` 只能把画面缩到 60–100%。
- **语言**：设置页「游戏语言」选简体中文，游戏内文字才会变。构建工具自身的界面是英文的
  （除非打了 `zh-ui.patch`）。
- **帧率**：游戏自己的逻辑帧率说了算。织梦岛/卡比是 60，荒野之息在 iPhone Air 上卡在 30
  （GPU 一帧 27ms，不够 60）。
- **存档**：在 app 的 `Documents/save`，删 app 就没了。
- **缓存绑定路径**：游戏目录改名或搬家，`*_build` 缓存作废，下次重头构建。

---

# 六、目录

```
<root>/
├── games/          你的游戏（每个一个子目录）
├── cert/           *.p12 + *.mobileprovision
├── keys/           prod.keys
├── src/            nxnative 源码
├── s2m             CLI
└── resign.sh       签名 + 安装
```

---

# 七、出问题了

```bash
./s2m doctor              # 先看这个：它会明确说缺哪个工具、哪个文件、哪台设备
```

| 现象 | 原因 |
|---|---|
| `unable to find utility "metal"` | 没接受 Xcode 许可，或 Metal Toolchain 没下载 |
| `xcodebuild: error: tool 'xcodebuild' requires Xcode` | `sudo xcode-select -s /Applications/Xcode.app` 没做 |
| 构建第一步就失败 | `keys/prod.keys` 缺失或不对 |
| `no profile found` / 构建用"临时 profile" | 这个游戏没有官方 profile，脚本会猜一个，大概率跑不起来 |
| 装不上 | 手机没解锁、没信任电脑、描述文件不含本机 UDID |
| 装好闪退 | 证书没在手机上信任；或描述文件缺 `increased-memory-limit` |
| 进游戏后退回桌面 | 看 app 的 `Documents/log.txt`，最后几行说明原因 |
| `--free` 报「Xcode 里没有登录 Apple ID」 | Xcode → Settings → Accounts 里加一个 Apple ID |
| `--free` 报「找不到 scheme」 | `NxNative.xcworkspace` 没生成，看 prepare-xcode 那步的输出 |

`*_build/logs/` 里有每一步的完整日志；`[RED]` 开头的行是宿主没实现的东西。

---

# 八、许可与致谢

本仓库的脚本（`setup.sh`、`s2m`、`resign.sh`）以 **MIT** 分发，见 `LICENSE`。

[`nxnative`](https://github.com/seedds/nxnative) 是构建的核心，同样是 MIT
（Copyright (c) 2026 seedds）。`setup.sh` 只负责克隆它；`zh-ui.patch` 是对它界面文字的
翻译补丁，属于衍生作品，同样以 MIT 分发 —— 详见 `NOTICE`。

本仓库**不包含**任何游戏、密钥或证书，也不提供获取它们的途径。
请只使用你自己拥有的游戏。

