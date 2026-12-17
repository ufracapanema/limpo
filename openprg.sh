#!/usr/bin/env bash
# Debian 13 (Trixie): lxde-core + Numix + Papirus-Dark + Firefox ESR + Plymouth
# Impressão (CUPS), compactadores/Xarchiver, PDF (Evince), ABNT2 e detecção HW/VM
#
# Uso via curl (usuário comum com sudo):
#   curl -fsSL "ENDERECO_DO_SCRIPT" | sudo bash
#
# Uso via curl (logado como root ou forçando usuário):
#   curl -fsSL "ENDERECO_DO_SCRIPT" | sudo bash -s -- SEU_USUARIO
#
# Especificando tema do Plymouth:
#   curl -fsSL "ENDERECO_DO_SCRIPT" | sudo bash -s -- SEU_USUARIO --plymouth spinner
#
# Apenas Plymouth:
#   curl -fsSL "ENDERECO_DO_SCRIPT" | sudo bash -s -- --plymouth-only

set -euo pipefail

# Cores e estilos ANSI
C_RESET='\033[0m'
C_BOLD='\033[1m'
C_DIM='\033[2m'
C_AZUL='\033[38;5;39m'
C_CIANO='\033[38;5;45m'
C_VERDE='\033[38;5;82m'
C_AMARELO='\033[38;5;220m'
C_VERMELHO='\033[38;5;196m'

LOG_FILE="/var/log/install-lxde.log"
ETAPA_ATUAL=0
ETAPA_TOTAL=11
PLYMOUTH_THEME="bgrt"

# Variáveis globais de hardware
CPU_VENDOR="desconhecido"
GPU_VENDORS=""
VM_TYPE="none"
PLYMOUTH_MODULES=()

trap 'printf "\r\033[K"; echo -e "\n${C_VERMELHO}${C_BOLD}✖ Erro na linha $LINENO.${C_RESET} Últimas linhas do log (${LOG_FILE}):\n"; tail -n 15 "$LOG_FILE" >&2 2>/dev/null || true' ERR

banner() {
  clear 2>/dev/null || true
  echo -e "${C_AZUL}${C_BOLD}"
  echo "  ╭──────────────────────────────────────────────────────╮"
  echo "  │       DEBIAN 13 (TRIXIE) • LXDE-CORE PADRÃO          │"
  echo "  │    Numix • Papirus-Dark • Firefox • Plymouth         │"
  echo "  ╰──────────────────────────────────────────────────────╯"
  echo -e "${C_RESET}"
}

etapa() {
  ETAPA_ATUAL=$((ETAPA_ATUAL + 1))
  echo -e "\n${C_AZUL}${C_BOLD}[${ETAPA_ATUAL}/${ETAPA_TOTAL}]${C_RESET} ${C_BOLD}$*${C_RESET}"
  echo "=== [$(date +%H:%M:%S)] $* ===" >> "$LOG_FILE"
}

ok()    { echo -e "  ${C_VERDE}✔${C_RESET} $*"; }
info()  { echo -e "  ${C_CIANO}•${C_RESET} ${C_DIM}$*${C_RESET}"; }
aviso() { echo -e "  ${C_AMARELO}▲${C_RESET} ${C_AMARELO}$*${C_RESET}"; }
erro()  { echo -e "\n  ${C_VERMELHO}${C_BOLD}✖ [ERRO]${C_RESET} $*\n" >&2; exit 1; }

# Barra de progresso real do APT usando descritor de arquivo separado (fd 3)
executar_apt() {
  local desc="$1"; shift
  local pct=0 msg_apt=""
  local filled empty bar space

  apt-get -o APT::Status-Fd=3 "$@" 3>&1 1>>"$LOG_FILE" 2>>"$LOG_FILE" | \
  while IFS=: read -r status pkg percent detalhe; do
    if [[ "$status" == "pmstatus" || "$status" == "dlstatus" ]]; then
      pct="${percent%.*}"
      [[ "$pct" =~ ^[0-9]+$ ]] || continue
      (( pct > 100 )) && pct=100

      filled=$(( pct / 5 ))
      empty=$(( 20 - filled ))
      printf -v bar "%${filled}s" ""; bar="${bar// /█}"
      printf -v space "%${empty}s" ""; space="${space// /░}"

      msg_apt="${detalhe:0:35}"
      printf "\r  ${C_CIANO}[%s%s]${C_RESET} ${C_BOLD}%3d%%${C_RESET} ${C_DIM}%-35s${C_RESET}" \
        "$bar" "$space" "$pct" "$msg_apt"
    fi
  done

  printf "\r\033[K"
  [[ -n "$desc" ]] && ok "$desc" || true
}

habilitar_repos_debian() {
  if [[ -f /etc/apt/sources.list.d/debian.sources ]]; then
    sed -i 's/^Components: main.*$/Components: main contrib non-free non-free-firmware/' /etc/apt/sources.list.d/debian.sources
  elif [[ -f /etc/apt/sources.list ]]; then
    sed -i -E 's/^(deb(-src)?\s+\S+\s+\S+)\s+main(\s+.*)?$/\1 main contrib non-free non-free-firmware/' /etc/apt/sources.list
  fi
}

detectar_hardware() {
  if command -v systemd-detect-virt >/dev/null; then
    VM_TYPE="$(systemd-detect-virt 2>/dev/null || echo "none")"
  fi

  if grep -qi "GenuineIntel" /proc/cpuinfo; then
    CPU_VENDOR="intel"
  elif grep -qi "AuthenticAMD" /proc/cpuinfo; then
    CPU_VENDOR="amd"
  fi

  local vga_info=""
  if command -v lspci >/dev/null; then
    vga_info="$(lspci -nn | grep -iE 'vga|3d|display' || true)"
  fi

  echo "$vga_info" | grep -qiE 'intel|8086:' && GPU_VENDORS="$GPU_VENDORS intel"
  echo "$vga_info" | grep -qiE 'amd|ati|radeon|1002:' && GPU_VENDORS="$GPU_VENDORS amd"
  echo "$vga_info" | grep -qiE 'nvidia|10de:' && GPU_VENDORS="$GPU_VENDORS nvidia"
  echo "$vga_info" | grep -qiE 'vmware|15ad:' && GPU_VENDORS="$GPU_VENDORS vmware"
  echo "$vga_info" | grep -qiE 'virtualbox|innotek|80ee:' && GPU_VENDORS="$GPU_VENDORS vbox"
  echo "$vga_info" | grep -qiE 'virtio|red hat|qemu|bochs|qxl|1af4:|1b36:' && GPU_VENDORS="$GPU_VENDORS qemu"
  GPU_VENDORS="$(echo "$GPU_VENDORS" | xargs)"

  info "CPU: ${CPU_VENDOR} | Vídeo: ${GPU_VENDORS:-genérico} | VM: ${VM_TYPE}"
}

instalar_drivers_hardware() {
  local pkg_optional=()

  if [[ "$VM_TYPE" != "none" ]]; then
    info "Máquina virtual detectada ($VM_TYPE)"
    case "$VM_TYPE" in
      kvm|qemu)
        PLYMOUTH_MODULES+=(virtio_gpu qxl bochs)
        pkg_optional+=(qemu-guest-agent spice-vdagent)
        ;;
      vmware)
        PLYMOUTH_MODULES+=(vmwgfx)
        pkg_optional+=(open-vm-tools-desktop)
        ;;
      oracle|virtualbox)
        PLYMOUTH_MODULES+=(vboxvideo)
        pkg_optional+=(virtualbox-guest-x11 virtualbox-guest-utils)
        ;;
      microsoft)
        pkg_optional+=(hyperv-daemons)
        ;;
    esac
  else
    if [[ "$CPU_VENDOR" == "intel" ]]; then
      pkg_optional+=(intel-microcode)
      info "Microcódigo Intel selecionado"
    elif [[ "$CPU_VENDOR" == "amd" ]]; then
      pkg_optional+=(amd64-microcode)
      info "Microcódigo AMD selecionado"
    fi

    local cpu_flags
    cpu_flags="$(awk -F: '/flags/{print $2; exit}' /proc/cpuinfo || echo "")"
    if echo "$cpu_flags" | grep -qw "avx2"; then
      info "CPU mais nova (AVX2): instalando aceleração de vídeo"
      pkg_optional+=(mesa-va-drivers mesa-vulkan-drivers lm-sensors)
      [[ "$CPU_VENDOR" == "intel" ]] && pkg_optional+=(intel-media-va-driver thermald)
    else
      info "CPU mais antiga (sem AVX2): ativando zram-tools para economizar RAM"
      pkg_optional+=(zram-tools libgl1-mesa-dri)
    fi

    [[ " $GPU_VENDORS " == *" intel "* ]] && PLYMOUTH_MODULES+=(i915)
    [[ " $GPU_VENDORS " == *" amd "* ]] && PLYMOUTH_MODULES+=(amdgpu radeon)
    [[ " $GPU_VENDORS " == *" nvidia "* ]] && PLYMOUTH_MODULES+=(nouveau)
  fi

  local total_pkgs=${#pkg_optional[@]}
  [[ "$total_pkgs" -eq 0 ]] && { ok "Nenhum driver extra necessário"; return; }

  local idx=0 pct=0 filled empty bar space
  for p in "${pkg_optional[@]}"; do
    idx=$((idx + 1))
    pct=$(( idx * 100 / total_pkgs ))
    filled=$(( pct / 5 ))
    empty=$(( 20 - filled ))
    printf -v bar "%${filled}s" ""; bar="${bar// /█}"
    printf -v space "%${empty}s" ""; space="${space// /░}"

    printf "\r  ${C_CIANO}[%s%s]${C_RESET} ${C_BOLD}%3d%%${C_RESET} ${C_DIM}Verificando %-24s${C_RESET}" \
      "$bar" "$space" "$pct" "$p..."

    if ! apt-get install -y --no-install-recommends "$p" >> "$LOG_FILE" 2>&1; then
      printf "\r\033[K"
      aviso "Pacote opcional '$p' indisponível nos repositórios."
    fi
  done

  if [[ -f /etc/default/zramswap ]]; then
    sed -i 's/^#*ALGO=.*/ALGO=lz4/' /etc/default/zramswap || true
    systemctl enable zramswap >> "$LOG_FILE" 2>&1 || true
  fi

  printf "\r\033[K"
  ok "Drivers e otimizações aplicados"
}

configurar_plymouth() {
  executar_apt "Pacotes do Plymouth instalados" install -y --no-install-recommends \
    plymouth plymouth-themes desktop-base initramfs-tools

  for mod in simpledrm "${PLYMOUTH_MODULES[@]}"; do
    if modinfo "$mod" >/dev/null 2>&1; then
      grep -qx "$mod" /etc/initramfs-tools/modules 2>/dev/null || echo "$mod" >> /etc/initramfs-tools/modules
    fi
  done

  if [[ ! -e /usr/share/plymouth/themes/bgrt/watermark.png ]] && [[ -d /usr/share/plymouth/themes/bgrt ]]; then
    for wm in \
      /usr/share/desktop-base/active-theme/plymouth/watermark.png \
      /usr/share/plymouth/debian-logo.png; do
      if [[ -f "$wm" ]]; then
        ln -sf "$wm" /usr/share/plymouth/themes/bgrt/watermark.png
        break
      fi
    done
  fi

  mkdir -p /etc/initramfs-tools/conf.d
  echo 'FRAMEBUFFER=y' > /etc/initramfs-tools/conf.d/splash

  if command -v update-grub >/dev/null; then
    mkdir -p /etc/default/grub.d
    cat > /etc/default/grub.d/99-plymouth.cfg <<'EOF'
for _p in quiet splash loglevel=3 vt.global_cursor_default=0; do
  case " $GRUB_CMDLINE_LINUX_DEFAULT " in
    *" $_p "*) ;;
    *) GRUB_CMDLINE_LINUX_DEFAULT="$GRUB_CMDLINE_LINUX_DEFAULT $_p" ;;
  esac
done
GRUB_TIMEOUT=2
GRUB_TIMEOUT_STYLE=hidden
GRUB_GFXMODE=auto
GRUB_GFXPAYLOAD_LINUX=keep
EOF
    info "Atualizando GRUB..."
    update-grub >> "$LOG_FILE" 2>&1
  else
    aviso "GRUB não encontrado. Adicione 'quiet splash' ao seu bootloader manualmente."
  fi

  local tema="$PLYMOUTH_THEME"
  if [[ ! -f "/usr/share/plymouth/themes/${tema}/${tema}.plymouth" ]]; then
    if [[ -f /usr/share/plymouth/themes/spinner/spinner.plymouth ]]; then
      aviso "Tema '${tema}' não encontrado, usando 'spinner'."
      tema="spinner"
    else
      aviso "Tema '${tema}' não encontrado (verifique com: plymouth-set-default-theme --list)."
      tema=""
    fi
  fi

  if [[ -n "$tema" ]]; then
    plymouth-set-default-theme "$tema" >> "$LOG_FILE" 2>&1
  fi

  info "Atualizando initramfs (pode levar alguns segundos)..."
  update-initramfs -u -k all >> "$LOG_FILE" 2>&1
  ok "Plymouth configurado${tema:+ (tema: $tema)}"
}

main() {
  [[ $EUID -eq 0 ]] || erro "Execute como root ou com sudo:  curl -fsSL URL | sudo bash"

  . /etc/os-release 2>/dev/null || true
  [[ "${ID:-}" == debian && "${VERSION_ID:-}" == 13 ]] || aviso "Este script foi otimizado para o Debian 13 (Trixie)."

  local USUARIO=""
  local ONLY_PLYMOUTH=0

  while [[ $# -gt 0 ]]; do
    case "$1" in
      --plymouth-only)
        ONLY_PLYMOUTH=1
        ;;
      --plymouth)
        shift
        PLYMOUTH_THEME="${1:-bgrt}"
        ;;
      *)
        USUARIO="$1"
        ;;
    esac
    shift
  done

  : > "$LOG_FILE"
  export DEBIAN_FRONTEND=noninteractive

  # Modo isolado: apenas Plymouth
  if [[ "$ONLY_PLYMOUTH" -eq 1 ]]; then
    ETAPA_TOTAL=3
    banner
    etapa "Configurando repositórios e atualizando lista de pacotes"
    habilitar_repos_debian
    executar_apt "Repositórios atualizados" update
    executar_apt "pciutils instalado" install -y --no-install-recommends pciutils

    etapa "Detectando hardware de vídeo"
    detectar_hardware
    [[ " $GPU_VENDORS " == *" intel "* ]] && PLYMOUTH_MODULES+=(i915)
    [[ " $GPU_VENDORS " == *" amd "* ]] && PLYMOUTH_MODULES+=(amdgpu radeon)
    [[ " $GPU_VENDORS " == *" nvidia "* ]] && PLYMOUTH_MODULES+=(nouveau)
    [[ "$VM_TYPE" == "kvm" || "$VM_TYPE" == "qemu" ]] && PLYMOUTH_MODULES+=(virtio_gpu qxl bochs)
    [[ "$VM_TYPE" == "vmware" ]] && PLYMOUTH_MODULES+=(vmwgfx)
    [[ "$VM_TYPE" == "oracle" || "$VM_TYPE" == "virtualbox" ]] && PLYMOUTH_MODULES+=(vboxvideo)
    ok "Módulos identificados"

    etapa "Configurando tela de inicialização (Plymouth)"
    configurar_plymouth

    echo -e "\n${C_VERDE}${C_BOLD}  ✔ Concluído! Reinicie com: systemctl reboot${C_RESET}\n"
    exit 0
  fi

  if [[ -z "$USUARIO" ]]; then
    USUARIO="${SUDO_USER:-}"
    if [[ -z "$USUARIO" || "$USUARIO" == "root" ]]; then
      USUARIO="$(logname 2>/dev/null || true)"
    fi
  fi

  banner
  [[ -n "$USUARIO" && "$USUARIO" != "root" ]] \
    && info "Usuário alvo: ${C_BOLD}$USUARIO${C_RESET}" \
    || info "Nenhum usuário comum detectado (use: sudo bash -s -- SEU_USUARIO)"
  info "Log detalhado: $LOG_FILE"

  # 1
  etapa "Configurando repositórios e atualizando o sistema"
  habilitar_repos_debian
  executar_apt "Lista de pacotes atualizada" update
  executar_apt "Sistema atualizado" upgrade -y

  # 2
  etapa "Instalando LXDE-core, Xorg, LightDM e utilitários"
  executar_apt "Base gráfica e aplicativos instalados" install -y --no-install-recommends \
    sudo lxde-core xorg lightdm lightdm-gtk-greeter \
    network-manager network-manager-gnome polkitd lxpolkit \
    gvfs gvfs-backends pulseaudio pavucontrol \
    lxterminal mousepad xdg-user-dirs pciutils \
    lxappearance evince firefox-esr firefox-esr-l10n-pt-br

  # 3
  etapa "Detectando hardware (CPU/Vídeo/VM) e aplicando otimizações"
  detectar_hardware
  instalar_drivers_hardware

  # 4
  etapa "Instalando serviços de impressão (CUPS)"
  executar_apt "Suporte a impressoras instalado" install -y --no-install-recommends \
    cups cups-client cups-bsd system-config-printer foomatic-db printer-driver-all
  systemctl enable cups >> "$LOG_FILE" 2>&1 || true
  ok "Serviço CUPS habilitado"

  # 5
  etapa "Instalando compactadores e interface gráfica (Xarchiver)"
  executar_apt "Xarchiver e compactadores instalados" install -y --no-install-recommends \
    xarchiver zip unzip p7zip-full tar gzip bzip2 xz-utils zstd lz4 cabextract cpio unrar-free
  apt-get install -y unrar >> "$LOG_FILE" 2>&1 || true

  # 6
  etapa "Instalando tema Numix, ícones Papirus e fallbacks essenciais"
  executar_apt "Pacotes visuais instalados" install -y --no-install-recommends \
    numix-gtk-theme papirus-icon-theme adwaita-icon-theme hicolor-icon-theme

  # 7
  etapa "Aplicando Numix e Papirus-Dark globalmente (mantendo temas padrão)"
  gtk-update-icon-cache -f /usr/share/icons/Papirus-Dark >> "$LOG_FILE" 2>&1 || true

  mkdir -p /etc/gtk-2.0 /etc/gtk-3.0
  cat > /etc/gtk-2.0/gtkrc <<'EOF'
gtk-theme-name="Numix"
gtk-icon-theme-name="Papirus-Dark"
gtk-font-name="Sans 10"
gtk-cursor-theme-name="Adwaita"
EOF
  cat > /etc/gtk-3.0/settings.ini <<'EOF'
[Settings]
gtk-theme-name=Numix
gtk-icon-theme-name=Papirus-Dark
gtk-application-prefer-dark-theme=1
gtk-font-name=Sans 10
gtk-cursor-theme-name=Adwaita
EOF

  if [[ -f /etc/xdg/openbox/rc.xml ]]; then
    awk '
      /<theme>/ { in_theme=1 }
      in_theme && /<name>/ { sub(/<name>[^<]*<\/name>/, "<name>Numix</name>"); in_theme=0 }
      { print }
    ' /etc/xdg/openbox/rc.xml > /etc/xdg/openbox/rc.xml.tmp && mv /etc/xdg/openbox/rc.xml.tmp /etc/xdg/openbox/rc.xml
  fi
  ok "Numix e Papirus-Dark definidos como padrão sem remover dependências"

  # 8
  etapa "Configurando tela de boot (Plymouth + GRUB + initramfs)"
  configurar_plymouth

  # 9
  etapa "Configurando LightDM, Firefox ESR e teclado ABNT2"
  mkdir -p /etc/lightdm/lightdm.conf.d /etc/lightdm/lightdm-gtk-greeter.conf.d
  cat > /etc/lightdm/lightdm.conf.d/50-usuarios.conf <<'EOF'
[Seat:*]
greeter-hide-users=false
user-session=LXDE
EOF
  cat > /etc/lightdm/lightdm-gtk-greeter.conf.d/50-tema.conf <<'EOF'
[greeter]
theme-name=Numix
icon-theme-name=Papirus-Dark
EOF
  systemctl enable lightdm >> "$LOG_FILE" 2>&1
  systemctl set-default graphical.target >> "$LOG_FILE" 2>&1

  if command -v firefox-esr >/dev/null 2>&1; then
    update-alternatives --set x-www-browser /usr/bin/firefox-esr >> "$LOG_FILE" 2>&1 || true
  fi
  if command -v localectl >/dev/null 2>&1; then
    localectl set-x11-keymap br abnt2 >> "$LOG_FILE" 2>&1 || true
  fi
  ok "LightDM (com lista de usuários), Firefox e ABNT2 configurados"

  # 10
  etapa "Configurando painel LXDE, permissões e pasta do usuário"
  if [[ -n "$USUARIO" && "$USUARIO" != "root" ]] && id "$USUARIO" &>/dev/null; then
    usermod -aG sudo,lpadmin "$USUARIO"
    local CASA GRUPO
    CASA="$(getent passwd "$USUARIO" | cut -d: -f6)"
    GRUPO="$(id -gn "$USUARIO")"

    mkdir -p "$CASA/.config/gtk-3.0" "$CASA/.config/openbox" "$CASA/.config/lxsession/LXDE"
    cp -f /etc/gtk-3.0/settings.ini "$CASA/.config/gtk-3.0/settings.ini"
    cp -f /etc/gtk-2.0/gtkrc "$CASA/.gtkrc-2.0"
    [[ -f /etc/xdg/openbox/rc.xml ]] && cp -f /etc/xdg/openbox/rc.xml "$CASA/.config/openbox/lxde-rc.xml"

    # Configura a sessão LXDE para o painel (lxpanel) já iniciar com Numix + Papirus-Dark
    cat > "$CASA/.config/lxsession/LXDE/desktop.conf" <<'EOF'
[Session]
window_manager=openbox-lxde
windows_manager/command=openbox
windows_manager/session=LXDE
panel/command=lxpanel
panel/session=LXDE
file_manager/command=pcmanfm
file_manager/session=LXDE
polkit/command=lxpolkit

[GTK]
sNet/ThemeName=Numix
sNet/IconThemeName=Papirus-Dark
sGtk/FontName=Sans 10
iNet/EnableEventSounds=0
iNet/EnableInputFeedbackSounds=0
EOF

    chown -R "$USUARIO:$GRUPO" "$CASA/.config/gtk-3.0" "$CASA/.config/openbox" "$CASA/.config/lxsession" "$CASA/.gtkrc-2.0"
    runuser -u "$USUARIO" -- xdg-user-dirs-update >> "$LOG_FILE" 2>&1 || true
    ok "Painel LXDE (Numix/Papirus-Dark) e grupos sudo/lpadmin aplicados para '$USUARIO'"
  else
    aviso "Etapa de usuário pulada (nenhum usuário comum informado)."
  fi

  # 11
  etapa "Limpando cache e pacotes órfãos"
  apt-get autoremove --purge -y >> "$LOG_FILE" 2>&1 || true
  apt-get clean >> "$LOG_FILE" 2>&1
  ok "Limpeza concluída"

  echo -e "\n${C_VERDE}${C_BOLD}  ╭──────────────────────────────────────────────────────╮"
  echo -e "  │  ✔ INSTALAÇÃO LXDE-CORE CONCLUÍDA COM SUCESSO!       │"
  echo -e "  │    Reinicie o sistema com: systemctl reboot          │"
  echo -e "  ╰──────────────────────────────────────────────────────╯${C_RESET}\n"
}

main "$@"
