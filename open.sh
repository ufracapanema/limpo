#!/usr/bin/env bash
set -euo pipefail

# ------------------------------------------------------------------------------
# Visual: Cores, Barra de Progresso e Log Limpo
# ------------------------------------------------------------------------------
LOG_FILE="/tmp/install-lxde.log"
: > "$LOG_FILE"

CYAN='\033[1;36m'
GREEN='\033[1;32m'
YELLOW='\033[1;33m'
RED='\033[1;31m'
GRAY='\033[0;90m'
WHITE='\033[1;37m'
NC='\033[0m'

TOTAL_STEPS=10
CURRENT_STEP=0

# Esconde/restaura o cursor do terminal ao finalizar ou cancelar (Ctrl+C)
cleanup() {
  tput cnorm 2>/dev/null || true
}
trap cleanup EXIT

draw_header() {
  clear
  echo -e "${CYAN}"
  echo "  ╔══════════════════════════════════════════════════════════╗"
  echo "  ║           INSTALADOR LXDE-CORE  •  DEBIAN 13             ║"
  echo "  ║        Numix • Papirus-Dark • Firefox • Impressão        ║"
  echo "  ╚══════════════════════════════════════════════════════════╝"
  echo -e "${NC}"
  echo -e "${GRAY}  Log detalhado salvo em: ${LOG_FILE}${NC}"
  echo ""
}

# Desenha barra de progresso: draw_bar <porcentagem> <mensagem>
draw_bar() {
  local pct="$1"
  local msg="$2"
  local width=34
  local filled=$(( pct * width / 100 ))
  local empty=$(( width - filled ))
  local bar_fill=""
  local bar_empty=""

  [ "$filled" -gt 0 ] && bar_fill=$(printf "%${filled}s" | tr ' ' '█')
  [ "$empty" -gt 0 ] && bar_empty=$(printf "%${empty}s" | tr ' ' '░')

  printf "\r  ${CYAN}[${GREEN}%s${GRAY}%s${CYAN}]${NC} ${WHITE}%3d%%${NC}  %-42s" \
    "$bar_fill" "$bar_empty" "$pct" "$msg"
}

# Executa um comando silenciosamente mostrando spinner + barra de progresso
run_step() {
  local label="$1"
  shift
  CURRENT_STEP=$((CURRENT_STEP + 1))
  local start_pct=$(( (CURRENT_STEP - 1) * 100 / TOTAL_STEPS ))
  local end_pct=$(( CURRENT_STEP * 100 / TOTAL_STEPS ))

  echo -e "\n=== [$CURRENT_STEP/$TOTAL_STEPS] $label ===" >> "$LOG_FILE"

  # Roda o comando em segundo plano gravando tudo no log
  "$@" >> "$LOG_FILE" 2>&1 &
  local pid=$!

  local frames=('⠋' '⠙' '⠹' '⠸' '⠼' '⠴' '⠦' '⠧' '⠇' '⠏')
  local i=0
  local fake_pct="$start_pct"

  while kill -0 "$pid" 2>/dev/null; do
    # Avança suavemente a porcentagem até 1% antes do fim da etapa
    if [ "$fake_pct" -lt $((end_pct - 1)) ]; then
      fake_pct=$((fake_pct + 1))
    fi
    draw_bar "$fake_pct" "${frames[$i]} $label"
    i=$(( (i + 1) % ${#frames[@]} ))
    sleep 0.25
  done

  if wait "$pid"; then
    draw_bar "$end_pct" "✔ $label"
    echo ""
  else
    echo ""
    echo -e "\n  ${RED}✖ Falha na etapa: $label${NC}"
    echo -e "  ${YELLOW}Últimas linhas do log ($LOG_FILE):${NC}"
    tail -n 15 "$LOG_FILE" | sed 's/^/    /'
    exit 1
  fi
}

# ------------------------------------------------------------------------------
# Verificação de privilégios
# ------------------------------------------------------------------------------
if [ "$EUID" -ne 0 ]; then
  if command -v sudo >/dev/null 2>&1; then
    SUDO="sudo"
  else
    echo -e "${RED}Erro: execute como root (#) ou instale o sudo.${NC}" >&2
    exit 1
  fi
else
  SUDO=""
fi

export DEBIAN_FRONTEND=noninteractive
tput civis 2>/dev/null || true
draw_header

# ------------------------------------------------------------------------------
# Etapas da Instalação
# ------------------------------------------------------------------------------

# 1. Atualização do sistema
step_update() {
  $SUDO apt-get update -y
  $SUDO apt-get upgrade -y
}
run_step "Atualizando sistema..." step_update

# 2. Pacotes base: LXDE-core, Xorg, LightDM, polkitd, temas, PDF e navegador
step_base() {
  $SUDO apt-get install -y --no-install-recommends \
    sudo \
    lxde-core \
    xorg \
    lightdm \
    lightdm-gtk-greeter \
    network-manager \
    network-manager-gnome \
    polkitd \
    lxpolkit \
    gvfs \
    gvfs-backends \
    pulseaudio \
    pavucontrol \
    lxterminal \
    mousepad \
    xdg-user-dirs \
    lxappearance \
    numix-gtk-theme \
    papirus-icon-theme \
    evince \
    firefox-esr \
    firefox-esr-l10n-pt-br
}
run_step "Instalando LXDE-core e apps..." step_base

# 3. Serviços de impressão
step_print() {
  $SUDO apt-get install -y --no-install-recommends \
    cups \
    cups-client \
    cups-bsd \
    system-config-printer \
    foomatic-db \
    printer-driver-all || true
  $SUDO systemctl enable cups || true
}
run_step "Instalando serviços de impressão..." step_print

# 4. Compactadores + Xarchiver
step_archive() {
  $SUDO apt-get install -y --no-install-recommends \
    xarchiver \
    zip \
    unzip \
    p7zip-full \
    tar \
    gzip \
    bzip2 \
    xz-utils \
    zstd \
    lz4 \
    cabextract \
    cpio \
    unrar-free || true
  $SUDO apt-get install -y unrar 2>/dev/null || true
}
run_step "Instalando compactadores e Xarchiver..." step_archive

# 5. Detecção de VM e geração do processador
step_hw() {
  local virt_type
  virt_type="$(systemd-detect-virt 2>/dev/null || echo "none")"

  if [ "$virt_type" != "none" ]; then
    echo "VM detectada: $virt_type"
    case "$virt_type" in
      kvm|qemu)
        $SUDO apt-get install -y --no-install-recommends qemu-guest-agent spice-vdagent || true
        ;;
      vmware)
        $SUDO apt-get install -y --no-install-recommends open-vm-tools-desktop || true
        ;;
      oracle)
        $SUDO apt-get install -y --no-install-recommends virtualbox-guest-x11 virtualbox-guest-utils || true
        ;;
      microsoft)
        $SUDO apt-get install -y --no-install-recommends hyperv-daemons || true
        ;;
    esac
  else
    local cpu_vendor cpu_flags
    cpu_vendor="$(awk -F: '/vendor_id/{print $2; exit}' /proc/cpuinfo | xargs || echo "unknown")"
    cpu_flags="$(awk -F: '/flags/{print $2; exit}' /proc/cpuinfo || echo "")"

    if [ "$cpu_vendor" = "GenuineIntel" ]; then
      $SUDO apt-get install -y intel-microcode 2>/dev/null || true
    elif [ "$cpu_vendor" = "AuthenticAMD" ]; then
      $SUDO apt-get install -y amd64-microcode 2>/dev/null || true
    fi

    if echo "$cpu_flags" | grep -qw "avx2"; then
      echo "CPU moderna (AVX2): instalando drivers de aceleração..."
      $SUDO apt-get install -y --no-install-recommends \
        mesa-va-drivers \
        mesa-vulkan-drivers \
        lm-sensors || true
      if [ "$cpu_vendor" = "GenuineIntel" ]; then
        $SUDO apt-get install -y --no-install-recommends intel-media-va-driver thermald || true
      fi
    else
      echo "CPU antiga (sem AVX2): ativando zram-tools..."
      $SUDO apt-get install -y --no-install-recommends \
        zram-tools \
        libgl1-mesa-dri || true
      if [ -f /etc/default/zramswap ]; then
        $SUDO sed -i 's/^#*ALGO=.*/ALGO=lz4/' /etc/default/zramswap || true
        $SUDO systemctl enable zramswap 2>/dev/null || true
      fi
    fi
  fi
}
run_step "Otimizando para CPU / VM..." step_hw

# 6. Limpeza de temas e ícones extras
step_clean_themes() {
  if [ -d /usr/share/themes ]; then
    for theme in /usr/share/themes/*; do
      [ -e "$theme" ] || continue
      case "$(basename "$theme")" in
        Numix*|Default|Raleigh|Emacs) ;;
        *) $SUDO rm -rf "$theme" ;;
      esac
    done
  fi

  if [ -d /usr/share/icons ]; then
    for icon in /usr/share/icons/*; do
      [ -e "$icon" ] || continue
      case "$(basename "$icon")" in
        Papirus*|hicolor|default|locolor|DMZ-*|Adwaita) ;;
        *) $SUDO rm -rf "$icon" ;;
      esac
    done
  fi

  $SUDO gtk-update-icon-cache -f /usr/share/icons/Papirus-Dark 2>/dev/null || true
}
run_step "Limpando temas e ícones extras..." step_clean_themes

# 7. Configura Numix (preferindo escuro) e Papirus-Dark como padrão
step_apply_themes() {
  $SUDO tee /etc/gtk-2.0/gtkrc >/dev/null <<'EOF'
gtk-theme-name="Numix"
gtk-icon-theme-name="Papirus-Dark"
gtk-font-name="Sans 10"
gtk-cursor-theme-name="Adwaita"
EOF

  $SUDO mkdir -p /etc/gtk-3.0
  $SUDO tee /etc/gtk-3.0/settings.ini >/dev/null <<'EOF'
[Settings]
gtk-theme-name=Numix
gtk-icon-theme-name=Papirus-Dark
gtk-application-prefer-dark-theme=1
gtk-font-name=Sans 10
gtk-cursor-theme-name=Adwaita
EOF

  if [ -f /etc/xdg/openbox/rc.xml ]; then
    $SUDO sed -i 's|<name>[^<]*</name>|<name>Numix</name>|' /etc/xdg/openbox/rc.xml || true
  fi

  if [ -f /etc/lightdm/lightdm-gtk-greeter.conf ]; then
    $SUDO sed -i 's/^#*theme-name=.*/theme-name=Numix/' /etc/lightdm/lightdm-gtk-greeter.conf || true
    $SUDO sed -i 's/^#*icon-theme-name=.*/icon-theme-name=Papirus-Dark/' /etc/lightdm/lightdm-gtk-greeter.conf || true
  fi
}
run_step "Aplicando Numix e Papirus-Dark..." step_apply_themes

# 8. Navegador padrão
step_browser() {
  if command -v firefox-esr >/dev/null 2>&1; then
    $SUDO update-alternatives --set x-www-browser /usr/bin/firefox-esr 2>/dev/null || true
  fi
}
run_step "Configurando Firefox ESR padrão..." step_browser

# 9. Teclado, pastas e LightDM
step_sysconfig() {
  xdg-user-dirs-update || true
  if command -v localectl >/dev/null 2>&1; then
    $SUDO localectl set-x11-keymap br abnt2 || true
  fi
  $SUDO systemctl enable lightdm
}
run_step "Ajustando teclado ABNT2 e LightDM..." step_sysconfig

# 10. Limpeza do apt
step_aptclean() {
  $SUDO apt-get autoremove -y
  $SUDO apt-get clean
}
run_step "Limpando cache de pacotes..." step_aptclean

# ------------------------------------------------------------------------------
# Interação final: Adicionar usuário aos grupos sudo e lpadmin
# ------------------------------------------------------------------------------
tput cnorm 2>/dev/null || true
echo ""
echo -e "  ${CYAN}──────────────────────────────────────────────────────────${NC}"
read -rp "  Digite o usuário para os grupos sudo e lpadmin (Enter pula): " TARGET_USER < /dev/tty || true

if [ -n "$TARGET_USER" ]; then
  if id "$TARGET_USER" >/dev/null 2>&1; then
    $SUDO usermod -aG sudo,lpadmin "$TARGET_USER"
    USER_HOME="$(getent passwd "$TARGET_USER" | cut -d: -f6)"
    if [ -n "$USER_HOME" ] && [ -d "$USER_HOME" ]; then
      $SUDO mkdir -p "$USER_HOME/.config/gtk-3.0" "$USER_HOME/.config/openbox"
      $SUDO cp -f /etc/gtk-3.0/settings.ini "$USER_HOME/.config/gtk-3.0/settings.ini"
      $SUDO cp -f /etc/gtk-2.0/gtkrc "$USER_HOME/.gtkrc-2.0"
      [ -f /etc/xdg/openbox/rc.xml ] && $SUDO cp -f /etc/xdg/openbox/rc.xml "$USER_HOME/.config/openbox/rc.xml"
      $SUDO chown -R "$TARGET_USER:$TARGET_USER" "$USER_HOME/.config/gtk-3.0" "$USER_HOME/.config/openbox" "$USER_HOME/.gtkrc-2.0"
    fi
    echo -e "  ${GREEN}✔ Usuário '${TARGET_USER}' configurado com sudo e lpadmin!${NC}"
  else
    echo -e "  ${YELLOW}⚠ Usuário '${TARGET_USER}' não encontrado.${NC}"
  fi
fi

echo ""
echo -e "  ${GREEN}╔══════════════════════════════════════════════════════════╗${NC}"
echo -e "  ${GREEN}║        INSTALAÇÃO CONCLUÍDA COM SUCESSO (100%)           ║${NC}"
echo -e "  ${GREEN}╚══════════════════════════════════════════════════════════╝${NC}"
echo -e "  ${GRAY}Reinicie o sistema (${WHITE}reboot${GRAY}) para iniciar o ambiente LXDE.${NC}"
echo ""
