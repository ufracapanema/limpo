#!/usr/bin/env bash
# Debian 13 (Trixie) minimo: Openbox + tint2 + jgmenu + picom
# pt-BR completo, Arc-Dark, Papirus escuro, deteccao automatica de hardware/VM/notebook
#
# Uso via curl (usuario comum com sudo):
#   curl -fsSL "ENDERECO_DO_SCRIPT" | sudo bash
#
# Uso via curl (logado como root ou forcando usuario):
#   curl -fsSL "ENDERECO_DO_SCRIPT" | sudo bash -s -- SEU_USUARIO
#
# Apenas Plymouth:
#   curl -fsSL "ENDERECO_DO_SCRIPT" | sudo bash -s -- --plymouth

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

LOG_FILE="/var/log/instalar-openbox.log"
ETAPA_ATUAL=0
ETAPA_TOTAL=14

trap 'printf "\r\033[K"; echo -e "\n${C_VERMELHO}${C_BOLD}✖ Erro na linha $LINENO.${C_RESET} Ultimas linhas do log (${LOG_FILE}):\n"; tail -n 15 "$LOG_FILE" >&2 2>/dev/null || true' ERR

banner() {
  clear 2>/dev/null || true
  echo -e "${C_AZUL}${C_BOLD}"
  echo "  ╭──────────────────────────────────────────────────────╮"
  echo "  │       DEBIAN 13 (TRIXIE) • OPENBOX MINIMAL           │"
  echo "  │    Arc-Dark • Papirus • Deteccao Automatica HW       │"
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

# Variaveis globais de hardware
CPU_VENDOR="desconhecido"
GPU_VENDORS=""
VM_TYPE="none"
TEM_BATERIA="false"
PLYMOUTH_MODULES=()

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

instalar() {
  executar_apt "" install -y --no-install-recommends "$@"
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

  if ls /sys/class/power_supply/BAT* >/dev/null 2>&1; then
    TEM_BATERIA="true"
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

  info "CPU: ${CPU_VENDOR} | Video: ${GPU_VENDORS:-generico} | VM: ${VM_TYPE} | Notebook/Bateria: ${TEM_BATERIA}"
}

instalar_drivers_hardware() {
  local pkg_optional=()

  # Microcodigo da CPU (apenas em hardware fisico)
  if [[ "$VM_TYPE" == "none" ]]; then
    if [[ "$CPU_VENDOR" == "intel" ]]; then
      pkg_optional+=(intel-microcode)
      info "Microcodigo Intel selecionado"
    elif [[ "$CPU_VENDOR" == "amd" ]]; then
      pkg_optional+=(amd64-microcode)
      info "Microcodigo AMD selecionado"
    fi
  fi

  # Firmwares gerais de rede e sistema
  pkg_optional+=(firmware-linux-free firmware-misc-nonfree firmware-iwlwifi \
                 firmware-realtek firmware-atheros firmware-brcm80211)

  # Drivers de Video
  if [[ " $GPU_VENDORS " == *" intel "* ]]; then
    PLYMOUTH_MODULES+=(i915)
    local cpu_model
    cpu_model="$(awk -F: '/^model[[:space:]]*:/ {gsub(/ /,"",$2); print $2; exit}' /proc/cpuinfo || echo 0)"
    if [[ "$cpu_model" -gt 0 && "$cpu_model" -lt 60 ]]; then
      info "Video Intel antigo (2a/3a geracao): i965-va-driver"
      pkg_optional+=(i965-va-driver)
    else
      info "Video Intel moderno (Broadwell+): intel-media-va-driver"
      pkg_optional+=(intel-media-va-driver intel-gpu-tools)
    fi
  fi

  if [[ " $GPU_VENDORS " == *" amd "* ]]; then
    info "Video AMD: firmware-amd-graphics + Mesa Vulkan/VA-API"
    PLYMOUTH_MODULES+=(amdgpu radeon)
    pkg_optional+=(firmware-amd-graphics libglx-mesa0 mesa-vulkan-drivers mesa-va-drivers mesa-vdpau-drivers)
  fi

  if [[ " $GPU_VENDORS " == *" nvidia "* ]]; then
    if apt-cache policy nvidia-driver 2>/dev/null | grep -q 'Candidate: [0-9]'; then
      info "Video NVIDIA: driver proprietario (non-free ativo)"
      PLYMOUTH_MODULES+=(nvidia nvidia_modeset nvidia_uvm nvidia_drm)
      pkg_optional+=(nvidia-driver firmware-misc-nonfree)
    else
      aviso "Repositorio contrib/non-free nao habilitado para NVIDIA. Usando driver livre Nouveau."
      PLYMOUTH_MODULES+=(nouveau)
      pkg_optional+=(xserver-xorg-video-nouveau mesa-vulkan-drivers)
    fi
  fi

  # Integracao para Maquinas Virtuais
  if [[ "$VM_TYPE" != "none" ]]; then
    info "Integracao de Maquina Virtual ($VM_TYPE)"
    case "$VM_TYPE" in
      kvm|qemu)
        PLYMOUTH_MODULES+=(virtio_gpu qxl bochs)
        pkg_optional+=(qemu-guest-agent spice-vdagent xserver-xorg-video-qxl)
        ;;
      oracle|virtualbox)
        PLYMOUTH_MODULES+=(vboxvideo)
        pkg_optional+=(virtualbox-guest-x11 virtualbox-guest-utils)
        ;;
      vmware)
        PLYMOUTH_MODULES+=(vmwgfx)
        pkg_optional+=(open-vm-tools open-vm-tools-desktop)
        ;;
      *)
        pkg_optional+=(xserver-xorg-video-fbdev xserver-xorg-video-vesa)
        ;;
    esac
  fi

  local total_pkgs=${#pkg_optional[@]}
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
      aviso "Pacote opcional '$p' indisponivel (verifique repositorios non-free-firmware)."
    fi
  done

  printf "\r\033[K"
  ok "Drivers e firmwares aplicados"
}

configurar_plymouth() {
  executar_apt "Pacotes do Plymouth instalados" install -y --no-install-recommends plymouth plymouth-themes initramfs-tools

  for mod in "${PLYMOUTH_MODULES[@]}"; do
    if modinfo "$mod" >/dev/null 2>&1; then
      grep -qx "$mod" /etc/initramfs-tools/modules 2>/dev/null || echo "$mod" >> /etc/initramfs-tools/modules
    fi
  done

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
    update-grub >> "$LOG_FILE" 2>&1
  else
    aviso "GRUB nao encontrado. Adicione 'quiet splash' ao seu bootloader manualmente."
  fi

  local tema=bgrt
  if [[ ! -f /usr/share/plymouth/themes/bgrt/bgrt.plymouth ]]; then
    tema=spinner
    aviso "Tema bgrt nao encontrado, usando spinner."
  fi
  plymouth-set-default-theme "$tema" >> "$LOG_FILE" 2>&1
  info "Atualizando initramfs (pode levar alguns segundos)..."
  update-initramfs -u -k all >> "$LOG_FILE" 2>&1
  ok "Plymouth configurado (tema: $tema)"
}

main() {
  [[ $EUID -eq 0 ]] || erro "Rode com sudo ou como root:  curl -fsSL URL | sudo bash"

  . /etc/os-release
  [[ "${ID:-}" == debian && "${VERSION_ID:-}" == 13 ]] || erro "Este script foi feito para o Debian 13."

  : > "$LOG_FILE"
  export DEBIAN_FRONTEND=noninteractive

  # Modo isolado: apenas Plymouth
  if [[ "${1:-}" == --plymouth ]]; then
    ETAPA_TOTAL=3
    banner
    etapa "Atualizando lista de pacotes"
    executar_apt "Repositorios atualizados" update
    instalar pciutils

    etapa "Detectando hardware de video"
    detectar_hardware
    [[ " $GPU_VENDORS " == *" intel "* ]] && PLYMOUTH_MODULES+=(i915)
    [[ " $GPU_VENDORS " == *" amd "* ]] && PLYMOUTH_MODULES+=(amdgpu radeon)
    [[ " $GPU_VENDORS " == *" nvidia "* ]] && PLYMOUTH_MODULES+=(nvidia nvidia_modeset nvidia_drm nouveau)
    [[ "$VM_TYPE" == "kvm" || "$VM_TYPE" == "qemu" ]] && PLYMOUTH_MODULES+=(virtio_gpu qxl)
    [[ "$VM_TYPE" == "vmware" ]] && PLYMOUTH_MODULES+=(vmwgfx)
    [[ "$VM_TYPE" == "oracle" || "$VM_TYPE" == "virtualbox" ]] && PLYMOUTH_MODULES+=(vboxvideo)
    ok "Modulos identificados"

    etapa "Configurando tela de inicializacao (Plymouth)"
    configurar_plymouth

    echo -e "\n${C_VERDE}${C_BOLD}  ✔ Concluido! Reinicie com: systemctl reboot${C_RESET}\n"
    exit 0
  fi

  local USUARIO="${1:-${SUDO_USER:-}}"
  [[ -n "$USUARIO" && "$USUARIO" != root ]] || erro "Informe o usuario:  curl -fsSL URL | sudo bash -s -- SEU_USUARIO"
  id "$USUARIO" &>/dev/null || erro "O usuario '$USUARIO' nao existe."

  local CASA GRUPO DATA
  CASA="$(getent passwd "$USUARIO" | cut -d: -f6)"
  GRUPO="$(id -gn "$USUARIO")"
  DATA="$(date +%Y%m%d-%H%M%S)"

  banner
  info "Usuario alvo: ${C_BOLD}$USUARIO${C_RESET} ($CASA)"
  info "Log detalhado: $LOG_FILE"

  etapa "Atualizando repositorios APT"
  executar_apt "Repositorios atualizados" update

  etapa "Instalando base grafica (Xorg + Mesa + Picom)"
  executar_apt "Servidor grafico e compositor instalados" install -y --no-install-recommends \
    xserver-xorg-core xserver-xorg-input-libinput xinit x11-xserver-utils x11-utils \
    libgl1-mesa-dri picom dbus-user-session dbus-x11 polkitd lxpolkit \
    ca-certificates xdg-utils xdg-user-dirs fonts-dejavu-core fonts-liberation \
    fonts-noto-color-emoji pciutils

  etapa "Detectando hardware e instalando drivers"
  detectar_hardware
  instalar_drivers_hardware

  etapa "Instalando Openbox, tint2, jgmenu, calendario e LightDM"
  executar_apt "Ambiente de janelas, menus, calendario e login instalados" install -y --no-install-recommends \
    openbox obconf tint2 jgmenu gsimplecal nitrogen arandr lightdm lightdm-gtk-greeter \
    python3-xdg menu menu-xdg

  etapa "Instalando gerenciamento de rede e audio compacto (PipeWire)"
  executar_apt "Rede e controle de audio instalados" install -y --no-install-recommends \
    network-manager network-manager-applet nm-connection-editor wpasupplicant wireless-regdb \
    pipewire-audio pipewire-pulse pipewire-alsa wireplumber rtkit pavucontrol volumeicon-alsa

  etapa "Instalando suporte a impressoras (CUPS)"
  executar_apt "Suporte a impressao instalado" install -y \
    cups cups-client cups-filters system-config-printer cups-pk-helper \
    printer-driver-all avahi-daemon ipp-usb

  etapa "Instalando aplicativos, compactadores, PDF, discos externos e Chromium"
  executar_apt "Aplicativos, Xarchiver, Atril, discos externos e Chromium instalados" install -y --no-install-recommends \
    xfce4-power-manager upower lxtask \
    xfce4-terminal thunar thunar-volman thunar-archive-plugin \
    xarchiver zip unzip p7zip-full unrar-free bzip2 xz-utils zstd tar gzip \
    ntfs-3g exfatprogs dosfstools mtools \
    atril gvfs gvfs-backends gvfs-fuse udisks2 tumbler \
    chromium chromium-l10n chromium-sandbox

  etapa "Instalando tema Arc-Dark e icones Papirus"
  executar_apt "Pacotes visuais instalados" install -y --no-install-recommends \
    arc-theme papirus-icon-theme adwaita-icon-theme librsvg2-common \
    gtk2-engines-murrine gnome-themes-extra dconf-cli dconf-gsettings-backend \
    gsettings-desktop-schemas

  etapa "Configurando idioma pt-BR completo e teclado ABNT2"
  executar_apt "Pacotes de localizacao instalados" install -y --no-install-recommends \
    locales locales-all gettext-base task-portuguese task-brazilian-portuguese \
    hunspell-pt-br console-setup keyboard-configuration
  sed -i 's/^# *pt_BR.UTF-8 UTF-8/pt_BR.UTF-8 UTF-8/' /etc/locale.gen
  grep -q '^pt_BR.UTF-8 UTF-8' /etc/locale.gen || echo 'pt_BR.UTF-8 UTF-8' >> /etc/locale.gen
  locale-gen >> "$LOG_FILE" 2>&1
  update-locale LANG=pt_BR.UTF-8 LANGUAGE=pt_BR:pt:en LC_MESSAGES=pt_BR.UTF-8 LC_ALL=pt_BR.UTF-8

  cat > /etc/profile.d/99-locale-ptbr.sh <<'EOF'
export LANG=pt_BR.UTF-8
export LANGUAGE=pt_BR:pt:en
export LC_MESSAGES=pt_BR.UTF-8
export LC_ALL=pt_BR.UTF-8
EOF
  chmod 644 /etc/profile.d/99-locale-ptbr.sh

  cat > /etc/default/keyboard <<'EOF'
XKBMODEL="abnt2"
XKBLAYOUT="br"
XKBVARIANT=""
XKBOPTIONS=""
BACKSPACE="guess"
EOF
  ok "Localizacao pt-BR completa e teclado ABNT2 definidos"

  etapa "Aplicando tema Arc-Dark global (GTK2/3/4, Openbox, LightDM, Chromium)"
  local TEMA=""
  if [[ -d "/usr/share/themes/Arc-Dark/gtk-3.0" ]]; then
    TEMA="Arc-Dark"
  else
    TEMA="Adwaita-dark"
    aviso "Arc-Dark nao encontrado, usando Adwaita-dark."
  fi
  local ICONES=Papirus-Dark

  local GTK_INI GTK2_RC
  GTK_INI="[Settings]
gtk-theme-name=$TEMA
gtk-icon-theme-name=$ICONES
gtk-font-name=DejaVu Sans 10
gtk-application-prefer-dark-theme=1"
  GTK2_RC="gtk-theme-name=\"$TEMA\"
gtk-icon-theme-name=\"$ICONES\"
gtk-font-name=\"DejaVu Sans 10\""

  mkdir -p /etc/gtk-2.0 /etc/gtk-3.0 /etc/gtk-4.0
  echo "$GTK_INI" > /etc/gtk-3.0/settings.ini
  echo "$GTK_INI" > /etc/gtk-4.0/settings.ini
  echo "$GTK2_RC" > /etc/gtk-2.0/gtkrc

  mkdir -p /etc/dconf/profile /etc/dconf/db/local.d
  [[ -f /etc/dconf/profile/user ]] || printf 'user-db:user\nsystem-db:local\n' > /etc/dconf/profile/user
  cat > /etc/dconf/db/local.d/00-tema <<EOF
[org/gnome/desktop/interface]
color-scheme='prefer-dark'
gtk-theme='$TEMA'
icon-theme='$ICONES'
EOF
  dconf update

  mkdir -p /etc/chromium.d
  echo 'export CHROMIUM_FLAGS="$CHROMIUM_FLAGS --force-dark-mode"' > /etc/chromium.d/modo-escuro

  # LightDM: tema Arc-Dark + lista de usuarios visivel
  mkdir -p /etc/lightdm/lightdm.conf.d /etc/lightdm/lightdm-gtk-greeter.conf.d
  cat > /etc/lightdm/lightdm.conf.d/50-usuarios.conf <<'EOF'
[Seat:*]
greeter-hide-users=false
EOF

  cat > /etc/lightdm/lightdm-gtk-greeter.conf.d/50-tema.conf <<EOF
[greeter]
theme-name=$TEMA
icon-theme-name=$ICONES
background=#2f343f
EOF

  # Tema Openbox escuro alinhado ao Arc-Dark com barra de titulo mais alta
  mkdir -p /usr/share/themes/Openbox-Escuro/openbox-3
  cat > /usr/share/themes/Openbox-Escuro/openbox-3/themerc <<'EOF'
border.width: 1
padding.width: 8
padding.height: 8
window.handle.width: 0
window.client.padding.width: 0
window.client.padding.height: 0
window.active.border.color: #262b33
window.inactive.border.color: #22262e
window.active.client.color: #383c4a
window.inactive.client.color: #2f343f
window.active.title.bg: flat solid
window.active.title.bg.color: #2f343f
window.inactive.title.bg: flat solid
window.inactive.title.bg.color: #262b33
window.active.label.bg: parentrelative
window.inactive.label.bg: parentrelative
window.active.label.text.color: #d3dae3
window.inactive.label.text.color: #7c818c
window.label.text.justify: center
window.active.button.*.bg: parentrelative
window.inactive.button.*.bg: parentrelative
window.active.button.*.image.color: #d3dae3
window.inactive.button.*.image.color: #7c818c
menu.border.width: 1
menu.border.color: #262b33
menu.title.bg: flat solid
menu.title.bg.color: #2f343f
menu.title.text.color: #5294e2
menu.items.bg: flat solid
menu.items.bg.color: #2f343f
menu.items.text.color: #d3dae3
menu.items.disabled.text.color: #7c818c
menu.items.active.bg: flat solid
menu.items.active.bg.color: #5294e2
menu.items.active.text.color: #ffffff
menu.separator.color: #383c4a
osd.border.width: 1
osd.border.color: #262b33
osd.bg: flat solid
osd.bg.color: #2f343f
osd.label.bg: parentrelative
osd.label.text.color: #d3dae3
EOF

  # Remove os temas extras do Openbox para deixar apenas Openbox-Escuro no obconf
  find /usr/share/themes -mindepth 2 -maxdepth 2 -type d -name "openbox-3" \
    ! -path "/usr/share/themes/Openbox-Escuro/openbox-3" -exec rm -rf {} +

  ok "Tema $TEMA, icones $ICONES, barra de janela ampliada e LightDM aplicados"

  etapa "Configurando ambiente do usuario ($USUARIO)"
  # Icone simbolico branco do Debian para o botao azul do menu
  mkdir -p /usr/local/share/icons
  cat > /usr/local/share/icons/debian-branco.svg <<'EOF'
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" width="24" height="24">
  <path fill="#ffffff" d="M12.6 2.1c-4.7-.4-9.1 2.8-10 7.4-.9 4.5 1.8 9.2 6.2 10.6 1.5.5 3.1.6 4.7.3.4-.1.6-.5.5-.9-.1-.4-.5-.6-.9-.5-1.3.3-2.7.2-4-.2-3.7-1.2-6-5.2-5.2-9 .8-3.9 4.5-6.6 8.5-6.2 3.4.3 6.2 2.9 6.6 6.3.3 2.7-1.1 5.3-3.4 6.6-1.8 1-4 .9-5.6-.3-1.3-1-1.9-2.7-1.5-4.3.3-1.2 1.3-2.2 2.5-2.5 1-.2 2 .1 2.7.8.5.5.7 1.3.5 2-.2.6-.7 1.1-1.3 1.2-.4.1-.7-.2-.8-.5-.1-.3.1-.6.4-.7.2-.1.3-.2.3-.4.1-.2 0-.5-.2-.6-.3-.3-.8-.4-1.2-.3-.6.1-1.1.6-1.2 1.2-.2.9.1 1.8.8 2.3 1.1.8 2.5.9 3.7.2 1.8-1 2.8-3 2.5-5.1-.4-4-3.7-7.1-7.7-7.5z"/>
</svg>
EOF

  # Wrapper robusto para o jgmenu dinamico (detecta novos programas instalados)
  cat > /usr/local/bin/menu-sistema <<'EOF'
#!/bin/sh
if pgrep -x jgmenu >/dev/null 2>&1; then
  pkill -x jgmenu
  exit 0
fi
exec jgmenu_run
EOF
  chmod 755 /usr/local/bin/menu-sistema

  # Script auxiliar para criar nova pasta na Area de Trabalho via menu do desktop
  cat > /usr/local/bin/nova-pasta-desktop <<'EOF'
#!/bin/sh
DIR="$(xdg-user-dir DESKTOP 2>/dev/null || echo "$HOME/Área de Trabalho")"
mkdir -p "$DIR"
BASE="$DIR/Nova Pasta"
DEST="$BASE"
N=2
while [ -e "$DEST" ]; do
  DEST="$BASE ($N)"
  N=$((N + 1))
done
mkdir -p "$DEST"
exec thunar "$DIR"
EOF
  chmod 755 /usr/local/bin/nova-pasta-desktop

  local TMP
  TMP="$(mktemp -d)"
  mkdir -p "$TMP/.config"/{openbox,tint2,jgmenu,volumeicon,picom,gtk-3.0,gtk-4.0}
  mkdir -p "$TMP/.config/xfce4/xfconf/xfce-perchannel-xml"
  echo "$GTK_INI" > "$TMP/.config/gtk-3.0/settings.ini"
  echo "$GTK_INI" > "$TMP/.config/gtk-4.0/settings.ini"
  echo "$GTK2_RC" > "$TMP/.gtkrc-2.0"

  # Montagem automatica de discos externos no Thunar
  cat > "$TMP/.config/xfce4/xfconf/xfce-perchannel-xml/thunar-volman.xml" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<channel name="thunar-volman" version="1.0">
  <property name="automount-drives" type="empty">
    <property name="enabled" type="bool" value="true"/>
  </property>
  <property name="automount-media" type="empty">
    <property name="enabled" type="bool" value="true"/>
  </property>
  <property name="autobrowse" type="empty">
    <property name="enabled" type="bool" value="true"/>
  </property>
</channel>
EOF

  # Garante icone de bateria ativo na bandeja quando for notebook
  cat > "$TMP/.config/xfce4/xfconf/xfce-perchannel-xml/xfce4-power-manager.xml" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<channel name="xfce4-power-manager" version="1.0">
  <property name="xfce4-power-manager" type="empty">
    <property name="show-tray-icon" type="bool" value="true"/>
  </property>
</channel>
EOF

  # Compositor picom leve para eliminar pontas pretas nos cantos arredondados
  cat > "$TMP/.config/picom/picom.conf" <<'EOF'
backend = "xrender";
vsync = true;
shadow = false;
fading = false;
corner-radius = 0;
unredir-if-possible = true;
EOF

  # Variaveis de idioma nativas da sessao Openbox
  cat > "$TMP/.config/openbox/environment" <<'EOF'
export LANG=pt_BR.UTF-8
export LANGUAGE=pt_BR:pt:en
export LC_MESSAGES=pt_BR.UTF-8
export LC_ALL=pt_BR.UTF-8
EOF

  # Configuracao do volumeicon: clique esquerdo abre o controle de volume (pavucontrol)
  cat > "$TMP/.config/volumeicon/volumeicon" <<'EOF'
[StatusIcon]
stepsize=5
onclick=pavucontrol
lclick_command=pavucontrol
mclick_command=
use_horizontal_slider=false
show_sound_level=true
hotkey_up=XF86AudioRaiseVolume
hotkey_down=XF86AudioLowerVolume
hotkey_mute=XF86AudioMute
use_gtk_theme=true
EOF

  # Aplicacao garantida do tema Openbox-Escuro, icones no menu e atalhos no rc.xml
  cp /etc/xdg/openbox/rc.xml "$TMP/.config/openbox/rc.xml"
  awk '
    /<theme>/ { in_theme=1 }
    in_theme && /<name>/ { sub(/<name>[^<]*<\/name>/, "<name>Openbox-Escuro</name>"); in_theme=0 }
    /<menu>/ { in_menu=1 }
    in_menu && /<showIcons>/ { sub(/<showIcons>[^<]*<\/showIcons>/, "<showIcons>yes</showIcons>"); in_menu=0 }
    { print }
  ' "$TMP/.config/openbox/rc.xml" > "$TMP/.config/openbox/rc.xml.tmp" && mv "$TMP/.config/openbox/rc.xml.tmp" "$TMP/.config/openbox/rc.xml"

  sed -i '/<\/keyboard>/i\
  <keybind key="W-t"><action name="Execute"><command>xfce4-terminal</command></action></keybind>\
  <keybind key="W-e"><action name="Execute"><command>thunar</command></action></keybind>\
  <keybind key="W-space"><action name="Execute"><command>menu-sistema</command></action></keybind>\
  <keybind key="C-S-Escape"><action name="Execute"><command>lxtask</command></action></keybind>' "$TMP/.config/openbox/rc.xml"

  # Menu original completo do Openbox em portugues com icones Papirus-Dark
  cat > "$TMP/.config/openbox/menu.xml" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<openbox_menu xmlns="http://openbox.org/3.4/menu">
  <menu id="apps-acessorios" label="Acessórios" icon="/usr/share/icons/Papirus-Dark/24x24/categories/applications-utilities.svg">
    <item label="Terminal" icon="/usr/share/icons/Papirus-Dark/24x24/apps/utilities-terminal.svg">
      <action name="Execute"><command>xfce4-terminal</command></action>
    </item>
    <item label="Gerenciador de arquivos" icon="/usr/share/icons/Papirus-Dark/24x24/apps/system-file-manager.svg">
      <action name="Execute"><command>thunar</command></action>
    </item>
    <item label="Compactador de arquivos" icon="/usr/share/icons/Papirus-Dark/24x24/apps/utilities-file-archiver.svg">
      <action name="Execute"><command>xarchiver</command></action>
    </item>
    <item label="Leitor de PDF" icon="/usr/share/icons/Papirus-Dark/24x24/apps/atril.svg">
      <action name="Execute"><command>atril</command></action>
    </item>
    <item label="Gerenciador de tarefas" icon="/usr/share/icons/Papirus-Dark/24x24/apps/utilities-system-monitor.svg">
      <action name="Execute"><command>lxtask</command></action>
    </item>
  </menu>

  <menu id="apps-internet" label="Internet" icon="/usr/share/icons/Papirus-Dark/24x24/categories/applications-internet.svg">
    <item label="Navegador Chromium" icon="/usr/share/icons/Papirus-Dark/24x24/apps/chromium.svg">
      <action name="Execute"><command>chromium</command></action>
    </item>
    <item label="Conexões de rede" icon="/usr/share/icons/Papirus-Dark/24x24/apps/preferences-system-network.svg">
      <action name="Execute"><command>nm-connection-editor</command></action>
    </item>
  </menu>

  <menu id="apps-config" label="Configurações" icon="/usr/share/icons/Papirus-Dark/24x24/categories/preferences-system.svg">
    <item label="Papel de parede" icon="/usr/share/icons/Papirus-Dark/24x24/apps/preferences-desktop-wallpaper.svg">
      <action name="Execute"><command>nitrogen</command></action>
    </item>
    <item label="Resolução de vídeo" icon="/usr/share/icons/Papirus-Dark/24x24/apps/video-display.svg">
      <action name="Execute"><command>arandr</command></action>
    </item>
    <item label="Controle de áudio" icon="/usr/share/icons/Papirus-Dark/24x24/apps/multimedia-volume-control.svg">
      <action name="Execute"><command>pavucontrol</command></action>
    </item>
    <item label="Impressoras" icon="/usr/share/icons/Papirus-Dark/24x24/apps/printer.svg">
      <action name="Execute"><command>system-config-printer</command></action>
    </item>
    <item label="Gerenciador de energia" icon="/usr/share/icons/Papirus-Dark/24x24/apps/xfce4-power-manager-settings.svg">
      <action name="Execute"><command>xfce4-power-manager-settings</command></action>
    </item>
    <item label="Aparência das janelas" icon="/usr/share/icons/Papirus-Dark/24x24/apps/obconf.svg">
      <action name="Execute"><command>obconf</command></action>
    </item>
  </menu>

  <menu id="system-menu" label="Sistema" icon="/usr/share/icons/Papirus-Dark/24x24/categories/applications-system.svg">
    <item label="Recarregar Openbox" icon="/usr/share/icons/Papirus-Dark/24x24/actions/view-refresh.svg">
      <action name="Reconfigure"/>
    </item>
    <item label="Reiniciar Openbox" icon="/usr/share/icons/Papirus-Dark/24x24/actions/system-reboot.svg">
      <action name="Restart"/>
    </item>
    <separator/>
    <item label="Encerrar sessão" icon="/usr/share/icons/Papirus-Dark/24x24/actions/system-log-out.svg">
      <action name="Exit"><prompt>yes</prompt></action>
    </item>
    <item label="Suspender" icon="/usr/share/icons/Papirus-Dark/24x24/actions/system-suspend.svg">
      <action name="Execute"><command>systemctl suspend</command></action>
    </item>
    <item label="Reiniciar computador" icon="/usr/share/icons/Papirus-Dark/24x24/actions/system-reboot.svg">
      <action name="Execute"><command>systemctl reboot</command></action>
    </item>
    <item label="Desligar computador" icon="/usr/share/icons/Papirus-Dark/24x24/actions/system-shutdown.svg">
      <action name="Execute"><command>systemctl poweroff</command></action>
    </item>
  </menu>

  <menu id="root-menu" label="Openbox">
    <separator label="Aplicativos"/>
    <menu id="apps-acessorios"/>
    <menu id="apps-internet"/>
    <item label="Todos os programas (Menu)" icon="/usr/share/icons/Papirus-Dark/24x24/categories/applications-other.svg">
      <action name="Execute"><command>menu-sistema</command></action>
    </item>
    <separator label="Área de Trabalho"/>
    <item label="Criar nova pasta" icon="/usr/share/icons/Papirus-Dark/24x24/actions/folder-new.svg">
      <action name="Execute"><command>nova-pasta-desktop</command></action>
    </item>
    <item label="Abrir terminal aqui" icon="/usr/share/icons/Papirus-Dark/24x24/apps/utilities-terminal.svg">
      <action name="Execute"><command>sh -c 'cd "$(xdg-user-dir DESKTOP 2>/dev/null || echo "$HOME")" && exec xfce4-terminal'</command></action>
    </item>
    <separator/>
    <menu id="apps-config"/>
    <menu id="system-menu"/>
  </menu>
</openbox_menu>
EOF

  # Ordem no systray: Rede -> Volume -> Bateria (se notebook) -> Data
  cat > "$TMP/.config/openbox/autostart" <<'EOF'
[ -x "$HOME/.screenlayout/padrao.sh" ] && "$HOME/.screenlayout/padrao.sh"
xsetroot -solid "#2f343f"
picom --config "$HOME/.config/picom/picom.conf" -b
nitrogen --restore &
tint2 &
lxpolkit &
(sleep 1; nm-applet) &
(sleep 3; volumeicon) &
if ls /sys/class/power_supply/BAT* >/dev/null 2>&1; then
  (sleep 5; xfce4-power-manager) &
else
  (sleep 5; xfce4-power-manager --no-daemon) &
fi
EOF

  # jgmenu hibrido: atalhos rapidos no topo + lista automatica de todos os programas instalados
  cat > "$TMP/.config/jgmenu/prepend.csv" <<'EOF'
Terminal,xfce4-terminal,utilities-terminal
Gerenciador de arquivos,thunar,system-file-manager
Navegador Chromium,chromium,chromium
Leitor de PDF,atril,document-viewer
Compactador de arquivos,xarchiver,utilities-file-archiver
Gerenciador de tarefas,lxtask,utilities-system-monitor
^sep()
EOF

  cat > "$TMP/.config/jgmenu/append.csv" <<'EOF'
^sep()
Configurações,^checkout(config),preferences-system
Sair,^checkout(sair),system-shutdown

^tag(config)
Voltar,^back(),go-previous
Rede,nm-connection-editor,network-workgroup
Áudio,pavucontrol,audio-volume-high
Resolução de vídeo,arandr,video-display
Impressoras,system-config-printer,printer
Papel de parede,nitrogen,preferences-desktop-wallpaper
Energia,xfce4-power-manager-settings,battery
Aparência das janelas,obconf,preferences-desktop-theme

^tag(sair)
Voltar,^back(),go-previous
Encerrar sessão,openbox --exit,system-log-out
Suspender,systemctl suspend,system-suspend
Reiniciar,systemctl reboot,system-reboot
Desligar,systemctl poweroff,system-shutdown
EOF

  cat > "$TMP/.config/jgmenu/jgmenurc" <<EOF
stay_alive = 0
tint2_look = 0
csv_cmd = pmenu
position_mode = fixed
menu_halign = left
menu_valign = bottom
menu_margin_x = 4
menu_margin_y = 38
menu_width = 260
menu_radius = 6
item_height = 30
font = DejaVu Sans 10
icon_size = 22
icon_theme = $ICONES
color_menu_bg = #2f343f 100
color_menu_border = #262b33 100
color_norm_bg = #2f343f 0
color_norm_fg = #d3dae3 100
color_sel_bg = #5294e2 100
color_sel_fg = #ffffff 100
color_sep_fg = #383c4a 100
EOF

  cat > "$TMP/.config/tint2/tint2rc" <<'EOF'
# fundo 1: painel principal (Arc-Dark base)
rounded = 0
border_width = 0
background_color = #22262e 96
border_color = #000000 0

# fundo 2: botao Debian azul Arc-Dark
rounded = 6
border_width = 0
background_color = #5294e2 95
border_color = #000000 0

# fundo 3: programa aberto em segundo plano (linha cinza embaixo)
rounded = 0
border_width = 2
border_sides = B
background_color = #000000 0
border_color = #7c818c 85

# fundo 4: programa ativo em foco (linha azul embaixo)
rounded = 0
border_width = 2
border_sides = B
background_color = #ffffff 8
border_color = #5294e2 100

# fundo 5: area dos aplicativos abertos (cinza mais claro que a barra)
rounded = 6
border_width = 0
background_color = #2f343f 95
border_color = #000000 0

panel_items = PTSC
panel_size = 100% 36
panel_position = bottom center horizontal
panel_background_id = 1
panel_padding = 4 2 6
panel_layer = top
strut_policy = follow_size
wm_menu = 1

button = new
button_icon = /usr/local/share/icons/debian-branco.svg
button_lclick_command = menu-sistema
button_background_id = 2
button_padding = 10 5

taskbar_mode = single_desktop
taskbar_padding = 4 0 4
taskbar_background_id = 5
task_text = 0
task_icon = 1
task_maximum_size = 38 34
task_padding = 7 4
task_background_id = 3
task_active_background_id = 4
mouse_left = toggle_iconify

systray_padding = 4 2 6
systray_icon_size = 22
systray_icon_theme = Papirus-Dark
systray_sort = none

time1_format = %H:%M
time2_format = %d/%m/%Y
time1_font = DejaVu Sans Bold 9
time2_font = DejaVu Sans 7
clock_font_color = #d3dae3 100
clock_padding = 6 0
clock_lclick_command = gsimplecal
EOF

  while IFS= read -r -d '' f; do
    rel="${f#"$TMP"/}"
    dest="$CASA/$rel"
    [[ -e "$dest" ]] && cp -a "$dest" "$dest.bak-$DATA"
    runuser -u "$USUARIO" -- mkdir -p "$(dirname "$dest")"
    install -o "$USUARIO" -g "$GRUPO" -m 644 "$f" "$dest"
  done < <(find "$TMP" -type f -print0)
  rm -rf "$TMP"
  runuser -u "$USUARIO" -- env LANG=pt_BR.UTF-8 LC_ALL=pt_BR.UTF-8 LC_MESSAGES=pt_BR.UTF-8 xdg-user-dirs-update --force >> "$LOG_FILE" 2>&1 || true

  for g in audio video netdev lpadmin plugdev render; do
    getent group "$g" >/dev/null && usermod -aG "$g" "$USUARIO"
  done
  ok "Arquivos do Openbox, tint2, picom, jgmenu e volumeicon gravados"

  etapa "Configurando tela de boot (Plymouth)"
  configurar_plymouth

  etapa "Ativando servicos do sistema"
  systemctl enable NetworkManager lightdm cups avahi-daemon >> "$LOG_FILE" 2>&1
  [[ "$VM_TYPE" == "kvm" || "$VM_TYPE" == "qemu" ]] && systemctl enable qemu-guest-agent >> "$LOG_FILE" 2>&1 || true
  [[ "$VM_TYPE" == "vmware" ]] && systemctl enable open-vm-tools >> "$LOG_FILE" 2>&1 || true
  systemctl set-default graphical.target >> "$LOG_FILE" 2>&1
  echo /usr/sbin/lightdm > /etc/X11/default-display-manager
  ok "LightDM, NetworkManager e servicos ativados"

  etapa "Finalizando rede e limpando cache"
  local IFACES=/etc/network/interfaces
  if [[ -f $IFACES ]]; then
    if grep -Eqs '^\s*iface\s+\S+\s+inet6?\s+static' "$IFACES" "$IFACES".d/* 2>/dev/null; then
      aviso "IP fixo detectado. $IFACES mantido intacto."
    else
      cp -a "$IFACES" "$IFACES.bak-$DATA"
      printf 'auto lo\niface lo inet loopback\n' > "$IFACES"
      info "Rede migrada para o NetworkManager (backup em $IFACES.bak-$DATA)"
    fi
  fi

  apt-get clean >> "$LOG_FILE" 2>&1
  ok "Cache limpo"

  echo -e "\n${C_VERDE}${C_BOLD}  ╭──────────────────────────────────────────────────────╮"
  echo -e "  │  ✔ INSTALACAO CONCLUIDA COM SUCESSO!                 │"
  echo -e "  │    Reinicie o sistema com: systemctl reboot          │"
  echo -e "  ╰──────────────────────────────────────────────────────╯${C_RESET}\n"
}

main "$@"
