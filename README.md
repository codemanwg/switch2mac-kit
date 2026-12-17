# switch2mac-kit

把 Switch 游戏打包成 Mac / iPhone 原生 app。是 [nxnative](https://github.com/seedds/nxnative) 的一层薄包装：安装、构建、签名、装进手机。

> **不含游戏、密钥或证书。** 那三样只能你自己准备。

---

## 快速开始

```bash
# 安装：建目录、拉 nxnative、装依赖、打中文补丁
tar xzf switch2mac-kit.tar.gz -C s2m-kit
cd s2m-kit && ./setup.sh

# 放文件（详见《准备》）
#   games/<游戏名>/  keys/prod.keys  cert/*.p12  cert/*.mobileprovision

# 检查环境，缺什么它会说
./s2m doctor

# 开跑
./s2m
```

装完的目录：

```
s2m-kit/
├── games/   游戏
├── cert/    证书
├── keys/    密钥
├── src/     nxnative 源码
├── s2m      命令行
└── resign.sh
```

---

## 准备

`setup.sh` 能装依赖，下面这些它做不了。

| 项 | 要求 |
|---|---|
| **Mac** | Apple silicon，macOS 26.6+ |
| **iPhone** | A17 Pro 或更新（15 Pro / 16 / 17 系列），iOS 26+ |
| **磁盘** | 约 `2 × 游戏体积 + 10 GB`（荒野之息原始文件 31 GB，要留 ~80 GB） |
| **Xcode** | 27.2 + Metal Toolchain（见下） |
| **游戏** | `.nsp` `.xci` `.nsz` `.xcz` → `games/<任意名字>/` |
| **密钥** | `prod.keys` → `keys/` |
| **证书** | 只有装 iPhone 需要；也可用 `--free` 跳过 |

Intel Mac 不行；iPhone 15 标准版及更早也不行 —— 老 GPU 读不了 BC 压缩纹理。

### Xcode 和 Metal Toolchain

一次性，约 15 分钟。

```bash
# ① App Store 装 Xcode 27.2（~3.7 GB），确认 /Applications/Xcode.app 存在

# ② 接受许可 + 首次启动（要管理员密码）
sudo xcodebuild -license accept
sudo xcodebuild -runFirstLaunch

# ③ 切到 Xcode（只装了 CommandLineTools 时必做）
sudo xcode-select -s /Applications/Xcode.app

# ④ Metal Toolchain（~840 MB）
xcodebuild -downloadComponent MetalToolchain

# ⑤ 验收：两条都要有输出
xcodebuild -version
xcrun -sdk macosx metal --version
```

> 跳过 ② 直接做 ④，会报 `cannot execute tool 'metal' due to missing Metal Toolchain` —— 真实原因是许可没同意。

> iOS 平台包：只有构建 iPhone 版才需要。Xcode 27 起通常随装自带，`xcrun --sdk iphoneos --show-sdk-version` 能出版本号就不用管。

### 游戏与密钥

一个游戏一个子目录，本体 / 更新 / DLC 放一起，脚本自己挑最新版本：

```
games/塞尔达-织梦岛/
├── The Legend of Zelda Links Awakening [01006bb00c6f0000][US][v0].nsp   本体
└── [UPD][v1.1.0][01006BB00C6F0800][v131072].nsz                        更新
```

`(1G+1U)` 这种整合 XCI 也行。

`keys/prod.keys` 缺了第一步解包就失败；`dev.keys` / `title.keys` 用不上。

游戏请从你自己的 Switch dump —— 本工具不提供、也不下载。

### 签名

装 iPhone 必须有签名，两条路：

| | 免费 Apple ID | 托管证书 |
|---|---|---|
| **准备文件** | 无 | `cert/*.p12` + `*.mobileprovision` |
| **命令** | `s2m build <游戏> --free` | `s2m install <游戏>` |
| **有效期** | 7 天 | 看证书，常见 1 年 |
| **联网** | 要 | 不要 |
| **数量** | 同时 3 个 app | 不限 |

描述文件必须满足两条，否则装上也打不开：

1. `ProvisionedDevices` 里有你这台设备的 UDID（或 App ID 是通配符 `TEAMID.*`）
2. 带 `increased-memory-limit` —— 没有它，荒野之息 3.8 GB 会被 iOS 直接杀掉

买之前问卖家一句：**「描述文件带 increased memory limit 吗？」**

### 证书密码

`.p12` 的封装密码，只用来解私钥。**不是** Apple ID 密码，**不是**锁屏密码。

`s2m` 的查找顺序：

| 顺序 | 来源 |
|---|---|
| 1 | `S2M_CERT_PASSWORD` 环境变量 |
| 2 | macOS 钥匙串（记住过的，服务名 `s2m-cert`） |
| 3 | 文件名规律：`certificate_password_1.p12` → `1` |
| 4 | `cert/` 说明文件里的 `password: xxx` 行 |
| 5 | 都没有才问你，输对了会问要不要记住 |

不写任何明文文件。

### 手机端信任

装完第一次打开会提示「不受信任的开发者」：

```
设置 → 通用 → VPN 与设备管理 → 开发者 App → 你的证书 → 信任
```

不信任 = 点图标闪退，跟构建无关。

---

## 命令

| 命令 | 作用 |
|---|---|
| `s2m` | 交互菜单 |
| `s2m list` | 列出游戏和已构建的包 |
| `s2m doctor` | 检查工具链 / 依赖 / 密钥 / 证书 / 设备 |
| `s2m build <游戏>` | 构建 iPhone IPA（需证书） |
| `s2m build <游戏> --mac` | 构建 Mac app |
| `s2m build <游戏> --free` | 免费 Apple ID 签名（7 天，无需证书） |
| `s2m install <游戏>` | 签名 + 装到手机 |
| `s2m install <游戏> --name "中文名"` | 主屏幕上的 app 名字（默认是游戏 NACP 里的英文名） |
| `s2m run <游戏>` | 构建 + 签名 + 安装 + 启动 |
| `s2m help` | 完整帮助 |

`<游戏>` 可写目录名，也可写 `s2m list` 的编号。

主屏幕显示的名字默认来自游戏自己的 NACP（通常英文）。改中文名：

```bash
./s2m build 八方旅人 --name "八方旅人"     # 写进 IPA，以后重装也是中文
./s2m install 八方旅人 --name "八方旅人"   # 只改这次安装（不重建 IPA）
```

---

## 两条路线各自做了什么

**证书**（默认）

```
解包 IPA → 取描述文件的 entitlements → codesign（你的 p12）
        → 塞回 embedded.mobileprovision → devicectl 装进手机
```

不联网，证书只在临时钥匙串用一次，用完销毁。
一张证书可以签多个游戏 —— iOS 校验的是 `application-identifier` 权限、不是 bundle id，各游戏保留自己的 id。

**免费 Apple ID**（`--free`）

```
读 Xcode 的团队 ID → --prepare-xcode 生成工程
→ xcodebuild -allowProvisioningUpdates（向 Apple 申请证书、登记设备）
→ devicectl 装进手机
```

前提：Xcode → Settings → Accounts 已登录 Apple ID；手机连着；**能联网**。
配额：7 天、同时 3 个 app、每周 10 个 App ID。

## 构建做了什么

```
游戏包 → 解包 ExeFS/RomFS → 重写游戏代码 → 拆 shader → 编译 Metal
      → 链接宿主 → 打包 .ipa 或 .app
```

首次 15–60 分钟；输入不变时复用缓存（几分钟到几十秒）。产物落在游戏自己的目录里。

**只写工作区所在的卷**：解包、shader 编译、derived data、打包产物都在游戏目录的 `*_build/` 里；
`TMPDIR` 和 `WORK` 也指到工作区的 `.tmp/`，不往 `/tmp` 或内部盘写大文件。
（macOS 自己的系统日志、Spotlight 索引等小量系统写入避免不了。）

`setup.sh` 会给 `src/` 打 `zh-ui.patch`，把启动页、齿轮菜单、设置项标签翻成中文 —— **游戏内文字另由「游戏语言」决定**。`--no-zh` 可跳过；上游改动导致打不上时会警告并保持英文。

---

## 常见问题

| 问题 | 原因 |
|---|---|
| 左右黑边 | 16:9 画面放进更高的手机屏。只有 profile 带 `screen_aspect` 的游戏（荒野之息、动物森友会）能渲染更高画面，其余改不了 |
| 游戏里还是英文 | 设置页「游戏语言」选简体中文 |
| 帧率上不去 | 游戏自己的逻辑帧率。织梦岛 / 卡比 60 fps；荒野之息在 iPhone Air 上卡 30（GPU 一帧 27 ms） |
| 存档在哪 | app 的 `Documents/save`，删 app 就没了 |
| 改了目录名后构建很慢 | 缓存绑定路径，`*_build` 作废 |
| 签名时要拿 IPA 两倍空间 | 解包时要一份等大的临时空间。`/tmp` 在系统盘不够用时：`TMPDIR=/Volumes/你的盘/tmp ./resign.sh …` |

## 排错

```bash
./s2m doctor        # 先跑这个
```

| 现象 | 原因 |
|---|---|
| `unable to find utility "metal"` | Xcode 许可没接受，或 Metal Toolchain 没下载 |
| 签名报 `errSecInternalComponent` / 0 valid identities | 缺 Apple WWDR G3 中间证书：`resign.sh` 会自动导入同目录的 `apple-wwdr-g3.cer` |
| `xcodebuild requires Xcode` | 没做 `sudo xcode-select -s` |
| 构建第一步就失败 | `keys/prod.keys` 缺失或不对 |
| 日志里出现「临时 profile」 | 该游戏没有官方 profile，脚本猜了一个，大概率跑不起来 |
| 装不上 | 手机没解锁 / 没信任电脑 / 描述文件不含本机 UDID |
| 装好闪退 | 证书没在手机上信任；或描述文件缺 `increased-memory-limit` |
| `--free` 说没登录 Apple ID | Xcode → Settings → Accounts |
| `--free` 找不到 scheme | `NxNative.xcworkspace` 没生成，看 prepare-xcode 的输出 |
| 进游戏退回桌面 | 看 app 的 `Documents/log.txt` |

日志位置：构建在 `<游戏>/<TITLEID>_build/logs/`，运行在设备上 app 容器的 `Documents/log.txt`。

### 装完 app 内部盘变小了？那是 CoreDevice 的安装缓存

`devicectl install` 会把整个 app 在内部盘留一份，用于下次同一 bundle id 的增量安装：

```
~/Library/Containers/com.apple.CoreDevice.CoreDeviceService/Data/
    Library/Caches/AppInstallationBinaryDeltas/<bundle id>/
```

每个装过的 app 一份，大小 ≈ app 本身体积。荒野之息 18GB 装一次，这里就多 18GB；
它会被系统算进「系统数据」，看起来像磁盘莫名其妙爆了。**这跟构建无关**（构建的写入全在工作区所在的卷），
只有安装会写这里。

删掉不影响手机上的 app，只是下次安装变成全量传输。

`s2m install` 装完会自动清掉这个缓存（一行提示 `已清理 CoreDevice 安装缓存（3.9G）`）。
想保留下来做增量安装：`S2M_KEEP_INSTALL_CACHE=1 ./s2m install …`。

手动清：

```bash
rm -rf ~/Library/Containers/com.apple.CoreDevice.CoreDeviceService/Data/Library/Caches/AppInstallationBinaryDeltas
```

---

## 发给别人

发**整个目录**或 `switch2mac-kit.tar.gz`。

> 不要只发 `setup.sh` —— 它要靠同目录的 `s2m`、`resign.sh`、`zh-ui.patch`，缺了会立刻报错退出。

对方解包后跑 `./setup.sh`，然后做《准备》里那几件事。

## 给 AI 助手

**必须由人类完成**（AI 反复试也没用）：

App Store 装 Xcode · 输入 sudo 密码 · 放置游戏 / 密钥 / 证书 · 手机上点信任 · 解锁手机

**三个容易误判的现象**：

1. `devicectl` 进程列表为空 **≠** 崩溃 —— 看 `Documents/log.txt` 或屏幕
2. 首次启动停在设置页 **≠** 卡死 —— 等点「开始游戏」，之后才有 `present` / `frame` 输出
3. `devicectl` 报 `unavailable` —— 几乎总是物理问题（没插 / 纯充电线 / 扩展坞 / 锁屏）

**验收顺序**：`doctor` → `build`（看 `done: …ipa`）→ `install`（`App installed`）→ launch → 拉日志。

**两条别自己重写的逻辑**：

- `.p12` 若是 AES-256/SHA256 加密，`security import` 会报 `MAC verification failed`（密码其实是对的）—— 先用 openssl 转 3DES/SHA1
- 别改 app 的 bundle id —— 会让多个游戏互相覆盖

---

## 许可

本仓库脚本 **MIT**，见 `LICENSE`。

[nxnative](https://github.com/seedds/nxnative) 同为 MIT（© 2026 seedds）；`zh-ui.patch` 是其界面文字的翻译补丁，属衍生作品，同样以 MIT 分发 —— 详见 `NOTICE`。

本仓库不含任何游戏、密钥或证书，也不提供获取途径。
