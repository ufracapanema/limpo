#!/usr/bin/env bash
set -euo pipefail

# ------------------------------------------------------------------------------
# Visual: Cores, Barra de Progresso Fluida por Etapa (0-100%) e Log Limpo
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

TOTAL_STEPS=11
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
  echo "  ║     Numix • Papirus-Dark • Firefox • Plymouth • CUPS     ║"
  echo "  ╚══════════════════════════════════════════════════════════╝"
  echo -e "${NC}"
  echo -e "${GRAY}  Log detalhado: ${LOG_FILE}${NC}"
  echo ""
}

draw_bar() {
  local pct="$1"
  local label="$2"
  local elapsed="$3"
  local detail="$4"
  local icon="$5"
  local width=24
  local filled=$(( pct * width / 100 ))
  local empty=$(( width - filled ))
  local bar_fill=""
  local bar_empty=""

  [ "$filled" -gt 0 ] && bar_fill=$(printf "%${filled}s" | tr ' ' '█')
  [ "$empty" -gt 0 ] && bar_empty=$(printf "%${empty}s" | tr ' ' '░')

  detail="${detail:0:26}"

  printf "\r\033[K  ${GRAY}[%2d/%d]${NC} ${CYAN}[${GREEN}%s${GRAY}%s${CYAN}]${NC} ${WHITE}%3d%%${NC} ${GRAY}%s${NC} %s %-22s ${GRAY}%s${NC}" \
    "$CURRENT_STEP" "$TOTAL_STEPS" "$bar_fill" "$bar_empty" "$pct" "$elapsed" "$icon" "$label" "$detail"
}

run_step() {
  local label="$1"
  shift
  CURRENT_STEP=$((CURRENT_STEP + 1))

  local start_ts start_line
  start_ts=$(date +%s)
  start_line=$(( $(wc -l < "$LOG_FILE") + 1 ))
  echo -e "\n=== [$CURRENT_STEP/$TOTAL_STEPS] $label ===" >> "$LOG_FILE"

  # Executa a função do Bash diretamente (sem stdbuf, pois stdbuf não aceita funções)
  "$@" >> "$LOG_FILE" 2>&1 &
  local pid=$!

  local frames=('⠋' '⠙' '⠹' '⠸' '⠼' '⠴' '⠦' '⠧' '⠇' '⠏')
  local i=0 pct=0 real_pct=0 detail="iniciando..." last_line="" tick=0

  while kill -0 "$pid" 2>/dev/null; do
    tick=$((tick + 1))
    local now_ts elapsed_s elapsed_fmt
    now_ts=$(date +%s)
    elapsed_s=$((now_ts - start_ts))
    elapsed_fmt=$(printf "%02d:%02d" $((elapsed_s / 60)) $((elapsed_s % 60)))

    last_line=$(tail -n +"$start_line" "$LOG_FILE" 2>/dev/null | tail -n 1 || true)

    if [[ "$last_line" =~ ^(pmstatus|dlstatus):[^:]+:([0-9]+(\.[0-9]+)?):(.*)$ ]]; then
      real_pct=${BASH_REMATCH[2]%.*}
      [ "$real_pct" -gt "$pct" ] && pct="$real_pct"
      detail="${BASH_REMATCH[4]}"
    elif [[ "$last_line" =~ ^(Unpacking|Setting\ up|Selecting|Preparing)\ ([^ ]+) ]]; then
      detail="${BASH_REMATCH[1]} ${BASH_REMATCH[2]}"
      [ "$pct" -lt 95 ] && [ $((tick % 2)) -eq 0 ] && pct=$((pct + 1))
    elif [[ "$last_line" =~ ^(Get|Hit|Ign):[0-9]+ ]]; then
      detail="baixando pacotes..."
      [ "$pct" -lt 85 ] && [ $((tick % 3)) -eq 0 ] && pct=$((pct + 1))
    else
      if [ "$pct" -lt 92 ] && [ $((tick % 4)) -eq 0 ]; then
        pct=$((pct + 1))
      fi
    fi

    [ "$pct" -gt 99 ] && pct=99
    draw_bar "$pct" "$label" "$elapsed_fmt" "$detail" "${frames[$i]}"
    i=$(( (i + 1) % ${#frames[@]} ))
    sleep 0.12
  done

  local end_ts elapsed_s elapsed_fmt
  end_ts=$(date +%s)
  elapsed_s=$((end_ts - start_ts))
  elapsed_fmt=$(printf "%02d:%02d" $((elapsed_s / 60)) $((elapsed_s % 60)))

  if wait "$pid"; then
    draw_bar 100 "$label" "$elapsed_fmt" "concluído" "${GREEN}✔${NC}"
    echo ""
  else
    draw_bar "$pct" "$label" "$elapsed_fmt" "ERRO" "${RED}✖${NC}"
    echo ""
    echo -e "\n  ${RED}✖ Falha na etapa: $label${NC}"
    echo -e "  ${YELLOW}Últimas linhas do log ($LOG_FILE):${NC}"
    tail -n 15 "$LOG_FILE" | sed 's/^/    /'
    exit 1
  fi
}

# Wrapper do apt-get usando stdbuf diretamente no binário apt-get (se disponível)
run_apt() {
  if command -v stdbuf >/dev/null 2>&1; then
    $SUDO stdbuf -oL -eL apt-get "$@"
  else
    $SUDO apt-get "$@"
  fi
}

apt_install() {
  run_apt install -y \
    -o Dpkg::Use-Pty=0 \
    -o APT::Status-Fd=1 \
    --no-install-recommends "$@"
}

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

# 1. Atualização
step_update() {
  run_apt update -y -o Dpkg::Use-Pty=0
  run_apt upgrade -y -o Dpkg::Use-Pty=0 -o APT::Status-Fd=1
}
run_step "Atualizando sistema" step_update

# 2. Pacotes base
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

# 3. Plymouth + tema bgrt
step_plymouth() {
  apt_install plymouth plymouth-themes || true
  if command -v plymouth-set-default-theme >/dev/null 2>&1; then
    $SUDO plymouth-set-default-theme -R bgrt || true
  fi
}
run_step "Plymouth (tema bgrt)" step_plymouth

# 4. Impressão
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

# 5. Compactadores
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
  run_apt install -y -o Dpkg::Use-Pty=0 -o APT::Status-Fd=1 unrar 2>/dev/null || true
}
run_step "Compactadores" step_archive

# 6. Drivers CPU / VM
step_hw() {
  local virt_type
  virt_type="$(systemd-detect-virt 2>/dev/null || echo "none")"

  if [ "$virt_type" != "none" ]; then
    case "$virt_type" in
      kvm|qemu) apt_install qemu-guest-agent spice-vdagent || true ;;
      vmware) apt_install open-vm-tools-desktop || true ;;
      oracle) apt_install virtualbox-guest-x11 virtualbox-guest-utils || true ;;
      microsoft) apt_install hyperv-daemons || true ;;
    esac
  else
    local cpu_vendor cpu_flags
    cpu_vendor="$(awk -F: '/vendor_id/{print $2; exit}' /proc/cpuinfo | xargs || echo "unknown")"
    cpu_flags="$(awk -F: '/flags/{print $2; exit}' /proc/cpuinfo || echo "")"

    if [ "$cpu_vendor" = "GenuineIntel" ]; then
      run_apt install -y -o Dpkg::Use-Pty=0 -o APT::Status-Fd=1 intel-microcode 2>/dev/null || true
    elif [ "$cpu_vendor" = "AuthenticAMD" ]; then
      run_apt install -y -o Dpkg::Use-Pty=0 -o APT::Status-Fd=1 amd64-microcode 2>/dev/null || true
    fi

    if echo "$cpu_flags" | grep -qw "avx2"; then
      apt_install mesa-va-drivers mesa-vulkan-drivers lm-sensors || true
      if [ "$cpu_vendor" = "GenuineIntel" ]; then
        apt_install intel-media-va-driver thermald || true
      fi
    else
      apt_install zram-tools libgl1-mesa-dri || true
      if [ -f /etc/default/zramswap ]; then
        $SUDO sed -i 's/^#*ALGO=.*/ALGO=lz4/' /etc/default/zramswap || true
        $SUDO systemctl enable zramswap 2>/dev/null || true
      fi
    fi
  fi
}
run_step "Drivers CPU / VM" step_hw

# 7. Limpeza de temas e ícones extras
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
run_step "Limpando temas" step_clean_themes

# 8. Aplica Numix, Papirus-Dark e Openbox SEM corromper o rc.xml
step_apply_themes() {
  $SUDO mkdir -p /etc/gtk-2.0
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

  # Altera SOMENTE o <name> dentro da seção <theme>...</theme>
  if [ -f /etc/xdg/openbox/rc.xml ]; then
    $SUDO sed -i '/<theme>/,/<\/theme>/ s|<name>[^<]*</name>|<name>Numix</name>|' /etc/xdg/openbox/rc.xml || true
  fi

  # LightDM: tema + ícones + exibir lista de usuários
  if [ -f /etc/lightdm/lightdm-gtk-greeter.conf ]; then
    $SUDO sed -i 's/^#*theme-name=.*/theme-name=Numix/' /etc/lightdm/lightdm-gtk-greeter.conf || true
    $SUDO sed -i 's/^#*icon-theme-name=.*/icon-theme-name=Papirus-Dark/' /etc/lightdm/lightdm-gtk-greeter.conf || true
  fi

  $SUDO mkdir -p /etc/lightdm/lightdm.conf.d
  $SUDO tee /etc/lightdm/lightdm.conf.d/50-show-users.conf >/dev/null <<'EOF'
[Seat:*]
greeter-hide-users=false
EOF
}
run_step "Numix, Papirus e LightDM" step_apply_themes

# 9. Navegador padrão
step_browser() {
  if command -v firefox-esr >/dev/null 2>&1; then
    $SUDO update-alternatives --set x-www-browser /usr/bin/firefox-esr 2>/dev/null || true
  fi
}
run_step "Firefox padrão" step_browser

# 10. Teclado e LightDM
step_sysconfig() {
  xdg-user-dirs-update || true
  if command -v localectl >/dev/null 2>&1; then
    $SUDO localectl set-x11-keymap br abnt2 || true
  fi
  $SUDO systemctl enable lightdm
}
run_step "Teclado e LightDM" step_sysconfig

# 11. Limpeza do apt
step_aptclean() {
  run_apt autoremove -y
  run_apt clean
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
