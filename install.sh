#!/bin/bash

# OpenClaw 一键安装与管理脚本 (全功能 WhatsApp 支持版)
# 适用系统: Debian / Ubuntu / CentOS / RHEL 等

# 颜色定义
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[0;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
PLAIN='\033[0m'

CONFIG_DIR="${HOME}/.openclaw"
CONFIG_FILE="${CONFIG_DIR}/openclaw.json"
SERVICE_FILE="/etc/systemd/system/openclaw.service"

check_root() {
    if [ $EUID -ne 0 ]; then
        echo -e "${RED}错误: 请使用 root 用户运行此脚本！${PLAIN}"
        exit 1
    fi
}

check_sys() {
    if [ -f /etc/os-release ]; then
        . /etc/os-release
        case "$ID" in
            debian|ubuntu|kali)
                PM="apt-get"
                NODE_REPO="https://deb.nodesource.com/setup_22.x"
                ;;
            centos|rhel|fedora|almalinux|rocky|ol)
                PM="yum"
                command -v dnf >/dev/null 2>&1 && PM="dnf"
                NODE_REPO="https://rpm.nodesource.com/setup_22.x"
                ;;
            *)
                echo -e "${RED}错误: 本脚本不支持当前系统: $ID${PLAIN}"
                exit 1
                ;;
        esac
    else
        echo -e "${RED}错误: 无法检测系统版本！${PLAIN}"
        exit 1
    fi
}

log_info() { echo -e "${GREEN}[INFO] $1${PLAIN}"; }
log_warn() { echo -e "${YELLOW}[WARN] $1${PLAIN}"; }
log_error() { echo -e "${RED}[ERROR] $1${PLAIN}"; }

# --- 新增：安装 WhatsApp 所需的底层浏览器依赖 ---
install_deps() {
    log_info "正在安装系统基础依赖及 WhatsApp 浏览器内核组件..."
    if [ "$PM" == "apt-get" ]; then
        apt-get update
        apt-get install -y curl git libnss3 libatk1.0-0 libatk-bridge2.0-0 libcups2 libdrm2 libxkbcommon0 libxcomposite1 libxdamage1 libxrandr2 libgbm1 libasound2 libpangocairo-1.0-0 libpango-1.0-0
    else
        $PM install -y curl git alsa-lib atk cups-libs gtk3 libXcomposite libXcursor libXdamage libXext libXi libXrandr libXscrnsaver libXtst pango at-spi2-atk libXt xorg-x11-server-Xvfb xorg-x11-xauth
    fi
}

# 安装 Node.js 22+
install_nodejs() {
    log_info "正在检查 Node.js 环境..."
    if command -v node >/dev/null 2>&1; then
        NODE_MAJOR=$(node -v | cut -d'v' -f2 | cut -d'.' -f1)
        if [ "$NODE_MAJOR" -ge 22 ]; then
            log_info "Node.js 版本符合要求。"
            return
        fi
    fi
    log_info "正在安装 Node.js 22.x..."
    curl -fsSL $NODE_REPO | bash -
    $PM install -y nodejs
}

# 安装 OpenClaw 核心 (全功能版)
install_openclaw_core() {
    log_info "正在通过 NPM 安装 OpenClaw 全功能版..."
    # 使用 --unsafe-perm 确保 WhatsApp 的底层 C++ 驱动能正确安装
    npm install -g openclaw@latest --unsafe-perm
    
    if command -v openclaw >/dev/null 2>&1; then
        log_info "OpenClaw 安装成功: $(openclaw --version)"
    else
        log_error "安装失败，请检查 NPM 网络连接。"
        exit 1
    fi
}

# 配置生成 (包含 WhatsApp 节点)
configure_openclaw() {
    mkdir -p "${CONFIG_DIR}"
    echo -e "${CYAN}--- 开始配置 ---${PLAIN}"
    read -p "请输入 API Base URL (例如 https://api.moonshot.cn/v1): " base_url
    read -p "请输入 API Key: " api_key
    read -p "请输入模型名称 (例如 moonshot-v1-8k): " model_name
    read -p "请输入 Telegram Bot Token: " bot_token
    read -p "请输入管理员 Telegram ID (必填): " admin_id
    read -p "请输入管理员 WhatsApp 手机号 (带国家码, 如 +86138...): " wa_id

    cat > "${CONFIG_FILE}" <<EOF
{
  "gateway": {
    "mode": "local",
    "bind": "loopback",
    "port": 18789
  },
  "models": {
    "providers": {
      "openai-compat": {
        "baseUrl": "${base_url}",
        "apiKey": "${api_key}",
        "api": "openai-completions",
        "models": [{ "id": "${model_name}", "name": "${model_name}" }]
      }
    }
  },
  "agents": {
    "defaults": {
      "model": { "primary": "openai-compat/${model_name}" }
    }
  },
  "channels": {
    "telegram": {
      "enabled": true,
      "botToken": "${bot_token}",
      "allowFrom": ["${admin_id}"]
    },
    "whatsapp": {
      "enabled": true,
      "allowFrom": ["${wa_id}"],
      "groups": { "*": { "requireMention": true } }
    }
  }
}
EOF
    log_info "配置文件已生成: ${CONFIG_FILE}"
}

setup_systemd() {
    cat > "${SERVICE_FILE}" <<EOF
[Unit]
Description=OpenClaw Gateway
After=network.target

[Service]
Type=simple
User=root
ExecStart=$(command -v openclaw) gateway --verbose
Restart=always
RestartSec=5
Environment=HOME=${HOME}

[Install]
WantedBy=multi-user.target
EOF
    systemctl daemon-reload
    systemctl enable openclaw
    systemctl restart openclaw
    log_info "服务已启动。"
}

# 菜单
show_menu() {
    clear
    echo -e "${CYAN}OpenClaw 全功能管理脚本 (支持 WhatsApp)${PLAIN}"
    echo -e "------------------------"
    echo -e "1. 彻底安装并配置 (推荐)"
    echo -e "2. 扫码登录 WhatsApp (必须先执行1)"
    echo -e "3. 启动 / 重启服务"
    echo -e "4. 停止服务"
    echo -e "5. 查看实时日志"
    echo -e "6. 卸载 OpenClaw"
    echo -e "0. 退出"
    echo -e "------------------------"
    read -p "请输入选项: " choice
    
    case "$choice" in
        1) install_deps && install_nodejs && install_openclaw_core && configure_openclaw && setup_systemd ;;
        2) 
            log_warn "即将显示二维码，请确保终端支持 UTF-8。"
            systemctl stop openclaw
            openclaw channels login whatsapp
            log_info "登录完成后，请选择选项3重启服务。"
            ;;
        3) systemctl restart openclaw && log_info "服务已重启" ;;
        4) systemctl stop openclaw && log_info "服务已停止" ;;
        5) journalctl -u openclaw -f ;;
        6) 
            systemctl stop openclaw && systemctl disable openclaw
            rm -f "${SERVICE_FILE}"
            npm uninstall -g openclaw
            rm -rf "${CONFIG_DIR}"
            log_info "已彻底卸载。"
            ;;
        0) exit 0 ;;
    esac
}

check_root
check_sys
while true; do show_menu; read -p "按回车继续..."; done