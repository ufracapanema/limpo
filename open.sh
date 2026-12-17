#!/usr/bin/env bash
set -euo pipefail

# ------------------------------------------------------------------------------
# Visual: Cores, Barra de Progresso Real por Etapa (0-100%) e Log Limpo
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
  echo -e "${GRAY}  Log detalhado: ${LOG_FILE}${NC}"
  echo ""
}

# Desenha a barra individual da etapa: draw_bar <pct> <step_label> <detail> <status_icon>
draw_bar() {
  local pct="$1"
  local label="$2"
  local detail="$3"
  local icon="$4"
  local width=26
  local filled=$(( pct * width / 100 ))
  local empty=$(( width - filled ))
  local bar_fill=""
  local bar_empty=""

  [ "$filled" -gt 0 ] && bar_fill=$(printf "%${filled}s" | tr ' ' '█')
  [ "$empty" -gt 0 ] && bar_empty=$(printf "%${empty}s" | tr ' ' '░')

  # Trunca o detalhe para não quebrar a linha no terminal
  detail="${detail:0:28}"

  printf "\r\033[K  ${GRAY}[%2d/%d]${NC} ${CYAN}[${GREEN}%s${GRAY}%s${CYAN}]${NC} ${WHITE}%3d%%${NC} %s %-24s ${GRAY}%s${NC}" \
    "$CURRENT_STEP" "$TOTAL_STEPS" "$bar_fill" "$bar_empty" "$pct" "$icon" "$label" "$detail"
}

# Executa um comando lendo o progresso REAL do apt-get (se houver) de 0% a 100%
run_step() {
  local label="$1"
  shift
  CURRENT_STEP=$((CURRENT_STEP + 1))

  local start_line
  start_line=$(( $(wc -l < "$LOG_FILE") + 1 ))
  echo -e "\n=== [$CURRENT_STEP/$TOTAL_STEPS] $label ===" >> "$LOG_FILE"

  "$@" >> "$LOG_FILE" 2>&1 &
  local pid=$!

  local frames=('⠋' '⠙' '⠹' '⠸' '⠼' '⠴' '⠦' '⠧' '⠇' '⠏')
  local i=0
  local pct=0
  local detail="iniciando..."
  local last_line=""
  local tick=0

  while kill -0 "$pid" 2>/dev/null; do
    tick=$((tick + 1))
    # Lê a última linha útil adicionada ao log nesta etapa
    last_line=$(tail -n +"$start_line" "$LOG_FILE" 2>/dev/null | grep -E '^(pmstatus:|dlstatus:|Get:|Hit:|Ign:|Unpacking |Setting up |Selecting )' | tail -n 1 || true)

    if [[ "$last_line" =~ ^(pmstatus|dlstatus):[^:]+:([0-9]+(\.[0-9]+)?):(.*)$ ]]; then
      # Progresso REAL fornecido pelo APT::Status-Fd
      local raw_pct="${BASH_REMATCH[2]}"
      local apt_msg="${BASH_REMATCH[4]}"
      pct=${raw_pct%.*}
      [ "$pct" -gt 99 ] && pct=99
      detail="$apt_msg"
    elif [[ "$last_line" =~ ^(Unpacking|Setting\ up|Selecting)\ ([^ ]+) ]]; then
      detail="${BASH_REMATCH[1]} ${BASH_REMATCH[2]}"
      [ "$pct" -lt 95 ] && [ $((tick % 3)) -eq 0 ] && pct=$((pct + 1))
    elif [[ "$last_line" =~ ^(Get|Hit|Ign):[0-9]+\ [^ ]+\ ([^ ]+) ]]; then
      detail="apt: ${BASH_REMATCH[2]}"
      [ "$pct" -lt 90 ] && [ $((tick % 4)) -eq 0 ] && pct=$((pct + 2))
    else
      # Para tarefas rápidas sem apt (limpeza, sed, cp), avança suavemente
      if [ "$pct" -lt 90 ] && [ $((tick % 2)) -eq 0 ]; then
        pct=$((pct + 5))
      fi
    fi

    draw_bar "$pct" "$label" "$detail" "${frames[$i]}"
    i=$(( (i + 1) % ${#frames[@]} ))
    sleep 0.15
  done

  if wait "$pid"; then
    draw_bar 100 "$label" "concluído" "${GREEN}✔${NC}"
    echo ""
  else
    draw_bar "$pct" "$label" "ERRO" "${RED}✖${NC}"
    echo ""
    echo -e "\n  ${RED}✖ Falha na etapa: $label${NC}"
    echo -e "  ${YELLOW}Últimas linhas do log ($LOG_FILE):${NC}"
    tail -n 15 "$LOG_FILE" | sed 's/^/    /'
    exit 1
  fi
}

# Wrapper do apt-get que ativa o status numérico real para a barra de progresso
apt_install() {
  $SUDO apt-get install -y -o APT::Status-Fd=1 --no-install-recommends "$@"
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
# Etapas da Instalação (cada uma vai de 0% a 100%)
# ------------------------------------------------------------------------------

# 1. Atualização do sistema
step_update() {
  $SUDO apt-get update -y
  $SUDO apt-get upgrade -y -o APT::Status-Fd=1
}
run_step "Atualizando sistema" step_update

# 2. Pacotes base: LXDE-core, Xorg, LightDM, polkitd, temas, PDF e navegador
step_base() {
  apt_install \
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
run_step "LXDE-core e apps" step_base

# 3. Serviços de impressão
step_print() {
  apt_install \
    cups \
    cups-client \
    cups-bsd \
    system-config-printer \
    foomatic-db \
    printer-driver-all || true
  $SUDO systemctl enable cups || true
}
run_step "Impressão (CUPS)" step_print

# 4. Compactadores + Xarchiver
step_archive() {
  apt_install \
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
  $SUDO apt-get install -y -o APT::Status-Fd=1 unrar 2>/dev/null || true
}
run_step "Compactadores/Xarchiver" step_archive

# 5. Detecção de VM e geração do processador
step_hw() {
  local virt_type
  virt_type="$(systemd-detect-virt 2>/dev/null || echo "none")"

  if [ "$virt_type" != "none" ]; then
    echo "VM detectada: $virt_type"
    case "$virt_type" in
      kvm|qemu)
        apt_install qemu-guest-agent spice-vdagent || true
        ;;
      vmware)
        apt_install open-vm-tools-desktop || true
        ;;
      oracle)
        apt_install virtualbox-guest-x11 virtualbox-guest-utils || true
        ;;
      microsoft)
        apt_install hyperv-daemons || true
        ;;
    esac
  else
    local cpu_vendor cpu_flags
    cpu_vendor="$(awk -F: '/vendor_id/{print $2; exit}' /proc/cpuinfo | xargs || echo "unknown")"
    cpu_flags="$(awk -F: '/flags/{print $2; exit}' /proc/cpuinfo || echo "")"

    if [ "$cpu_vendor" = "GenuineIntel" ]; then
      $SUDO apt-get install -y -o APT::Status-Fd=1 intel-microcode 2>/dev/null || true
    elif [ "$cpu_vendor" = "AuthenticAMD" ]; then
      $SUDO apt-get install -y -o APT::Status-Fd=1 amd64-microcode 2>/dev/null || true
    fi

    if echo "$cpu_flags" | grep -qw "avx2"; then
      echo "CPU moderna (AVX2): instalando drivers de aceleração..."
      apt_install \
        mesa-va-drivers \
        mesa-vulkan-drivers \
        lm-sensors || true
      if [ "$cpu_vendor" = "GenuineIntel" ]; then
        apt_install intel-media-va-driver thermald || true
      fi
    else
      echo "CPU antiga (sem AVX2): ativando zram-tools..."
      apt_install \
        zram-tools \
        libgl1-mesa-dri || true
      if [ -f /etc/default/zramswap ]; then
        $SUDO sed -i 's/^#*ALGO=.*/ALGO=lz4/' /etc/default/zramswap || true
        $SUDO systemctl enable zramswap 2>/dev/null || true
      fi
    fi
  fi
}
run_step "Drivers CPU / VM" step_hw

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
run_step "Limpando temas extras" step_clean_themes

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
gtk-font-name="Sans 10"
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
run_step "Temas Numix e Papirus" step_apply_themes

# 8. Navegador padrão
step_browser() {
  if command -v firefox-esr >/dev/null 2>&1; then
    $SUDO update-alternatives --set x-www-browser /usr/bin/firefox-esr 2>/dev/null || true
  fi
}
run_step "Firefox ESR padrão" step_browser

# 9. Teclado, pastas e LightDM
step_sysconfig() {
  xdg-user-dirs-update || true
  if command -v localectl >/dev/null 2>&1; then
    $SUDO localectl set-x11-keymap br abnt2 || true
  fi
  $SUDO systemctl enable lightdm
}
run_step "Teclado ABNT2 e LightDM" step_sysconfig

# 10. Limpeza do apt
step_aptclean() {
  $SUDO apt-get autoremove -y
  $SUDO apt-get clean
}
run_step "Limpando cache apt" step_aptclean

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
