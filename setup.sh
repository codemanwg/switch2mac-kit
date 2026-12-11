#!/bin/bash
# setup.sh — 搭好 switch2mac 的工作目录：拉 nxnative、装依赖、放好 CLI 和签名脚本。
#
#   ./setup.sh                 装到 ~/switch2mac
#   ./setup.sh /Volumes/SSD/s2m  装到指定目录
#   ./setup.sh --no-clone       不拉源码（已经有了/稍后自己放）
#   ./setup.sh --skip-deps      不装 Python 和 Homebrew 依赖
#   ./setup.sh --no-zh          不打中文界面补丁（默认会打，构建出的 app 界面是中文）
#
# 装完的目录结构（证书、密钥、游戏都由你自己放，不含在仓库里）：
#
#   <root>/
#   ├── games/      每个游戏一个子目录，放 .nsp/.xci/.nsz
#   ├── cert/       你的 *.p12 + *.mobileprovision
#   ├── keys/       prod.keys
#   ├── src/        nxnative 源码
#   ├── s2m         CLI
#   └── resign.sh   签名脚本
set -uo pipefail

SELF="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# setup.sh 只是安装器：s2m、resign.sh、zh-ui.patch 必须和它在一起
for need in s2m resign.sh; do
  if [ ! -f "$SELF/$need" ]; then
    echo "缺少 $SELF/$need —— 请把整个 kit/ 目录一起发过去，不要只发 setup.sh" >&2
    exit 1
  fi
done

DEST="$HOME/switch2mac"
DO_CLONE=1
DO_DEPS=1
DO_ZH=1

while [ $# -gt 0 ]; do
  case "$1" in
    --no-clone)  DO_CLONE=0 ;;
    --skip-deps) DO_DEPS=0 ;;
    --no-zh)     DO_ZH=0 ;;
    -h|--help)   sed -n '2,18p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; exit 0 ;;
    -*)          echo "未知选项: $1" >&2; exit 1 ;;
    *)           DEST="$1" ;;
  esac
  shift
done

bold() { printf '\033[1m%s\033[0m\n' "$*"; }
ok()   { printf '\033[32m  ✅ %s\033[0m\n' "$*"; }
dim()  { printf '\033[2m%s\033[0m\n' "$*"; }
err()  { printf '\033[31m%s\033[0m\n' "$*" >&2; }

bold "安装到 $DEST"
mkdir -p "$DEST"/{games,cert,keys,src}
ok "目录：games cert keys src"

cp "$SELF/s2m" "$SELF/resign.sh" "$DEST/"
chmod +x "$DEST/s2m" "$DEST/resign.sh"
ok "CLI：s2m、resign.sh"

if [ "$DO_CLONE" = 1 ]; then
  if [ -d "$DEST/src/.git" ]; then
    bold "更新 nxnative"
    git -C "$DEST/src" pull --ff-only >/dev/null 2>&1 && ok "已更新" || dim "  更新失败（本地改动？），保持原样"
  else
    bold "拉取 nxnative（约 370 MB）"
    if git clone --depth 1 https://github.com/seedds/nxnative.git "$DEST/src"; then
      ok "源码就位"
    else
      err "克隆失败：检查网络后重跑 ./setup.sh --skip-deps"
      exit 1
    fi
  fi
else
  dim "  跳过源码（--no-clone）"
fi

# 中文界面：settings.tsv 的标签/说明、语言名、iOS 启动页与齿轮菜单
if [ "$DO_ZH" = 1 ] && [ -f "$DEST/src/scripts/build_ipa_from_nsp.py" ] && [ -f "$SELF/zh-ui.patch" ]; then
  bold "中文界面补丁"
  if git -C "$DEST/src" apply --check "$SELF/zh-ui.patch" 2>/dev/null; then
    git -C "$DEST/src" apply "$SELF/zh-ui.patch" && ok "已应用（构建出来的 app 是中文界面）"
  elif git -C "$DEST/src" apply --check --reverse "$SELF/zh-ui.patch" 2>/dev/null; then
    ok "已经应用过"
  else
    err "补丁应用失败（上游源码可能已改动）：跳过，界面保持英文"
    dim "  手动尝试：git -C $DEST/src apply --3way $SELF/zh-ui.patch"
  fi
fi

if [ "$DO_DEPS" = 1 ]; then
  bold "Python 依赖"
  python3 -m pip install -q --upgrade lz4 "capstone>=5,<6" fonttools zbic backports.zstd nsz 2>/dev/null \
    && ok "已安装（lz4 capstone fonttools zbic backports.zstd nsz）" \
    || err "安装失败：用 python3 -m pip install lz4 \"capstone>=5,<6\" fonttools zbic backports.zstd nsz 手动装"

  if command -v brew >/dev/null 2>&1; then
    bold "Homebrew 工具"
    for f in xcodegen glslang zstd; do
      if brew list --formula "$f" >/dev/null 2>&1; then
        ok "$f 已装"
      else
        brew install "$f" >/dev/null 2>&1 && ok "$f 已装" || err "$f 安装失败（brew install $f）"
      fi
    done
  else
    dim "  没有 Homebrew，跳过 xcodegen/glslang/zstd（brew install 那三个）"
  fi
fi

bold "还差的手动步骤"
cat <<'EOF'
  1) 装 Xcode（App Store），然后：
       sudo xcode-select -s /Applications/Xcode.app
       xcodebuild -downloadComponent MetalToolchain

  2) 放文件：
       games/<游戏名>/   ← .nsp / .xci / .nsz（含更新和 DLC 就一起放）
       keys/prod.keys
       cert/*.p12  cert/*.mobileprovision

  3) 检查环境：
       cd <上面那个目录> && ./s2m doctor

  4) 开跑：
       ./s2m
EOF

bold "下一步"
dim "  cd $DEST && ./s2m doctor"
