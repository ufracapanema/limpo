#!/usr/bin/env bash
# ==============================================================================
# Debian Minimo -> Escritorio (XFCE)
# Visual inspirado no layout classico do Windows XP (Orchis-Light + Papirus)
# Suite Office: ONLYOFFICE via Flatpak (Flathub)
# ==============================================================================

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

LOG_FILE="/var/log/instalar-escritorio-xfce.log"
ETAPA_ATUAL=0
ETAPA_TOTAL=8

trap 'printf "\r\033[K"; echo -e "\n${C_VERMELHO}${C_BOLD}✖ Erro na linha $LINENO.${C_RESET} Ultimas linhas do log (${LOG_FILE}):\n"; tail -n 15 "$LOG_FILE" >&2 2>/dev/null || true' ERR

banner() {
  clear 2>/dev/null || true
  echo -e "${C_AZUL}${C_BOLD}"
  echo "  ╭──────────────────────────────────────────────────────╮"
  echo "  │       DEBIAN MINIMO • XFCE ESCRITORIO                │"
  echo "  │   Orchis-Light • Papirus • ONLYOFFICE (Flatpak)      │"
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

executar_apt() {
  local desc="$1"; shift
  local pct=0 msg_apt=""
  local filled empty bar space

  # Desativa temporariamente o pipefail para capturar o codigo de saida real do apt
  set +o pipefail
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
  local apt_status=${PIPESTATUS[0]}
  set -o pipefail

  printf "\r\033[K"
  if [[ "$apt_status" -ne 0 ]]; then
    erro "Falha ao executar apt-get $*. Veja o final do log: tail -n 20 $LOG_FILE"
  fi
  [[ -n "$desc" ]] && ok "$desc" || true
}

main() {
  [[ $EUID -eq 0 ]] || erro "Execute este script como root ou com sudo: sudo bash $0"

  : > "$LOG_FILE"
  export DEBIAN_FRONTEND=noninteractive

  local TARGET_USER="${1:-${SUDO_USER:-$(id -un 1000 2>/dev/null || echo "")}}"
  if [[ -z "$TARGET_USER" || "$TARGET_USER" == "root" ]]; then
    read -rp "  Digite o nome do usuario de escritorio para aplicar o visual: " TARGET_USER
  fi
  id "$TARGET_USER" &>/dev/null || erro "O usuario '$TARGET_USER' nao existe."

  local TARGET_HOME
  TARGET_HOME="$(getent passwd "$TARGET_USER" | cut -d: -f6)"

  banner
  info "Usuario alvo: ${C_BOLD}$TARGET_USER${C_RESET} ($TARGET_HOME)"
  info "Log detalhado: $LOG_FILE"

  etapa "Atualizando repositorios e o sistema"
  executar_apt "Lista de pacotes atualizada" update
  executar_apt "Sistema atualizado" upgrade -y

  etapa "Instalando XFCE minimo, LightDM e servidor grafico"
  executar_apt "Base grafica, XFCE e LightDM instalados" install -y --no-install-recommends \
    xorg \
    xfce4 \
    xfce4-goodies \
    xfce4-whiskermenu-plugin \
    lightdm \
    lightdm-gtk-greeter \
    network-manager \
    network-manager-applet \
    pulseaudio \
    pavucontrol \
    gvfs-backends \
    polkitd \
    lxpolkit \
    dbus-x11 \
    git \
    curl \
    wget \
    sassc \
    gtk2-engines-murrine \
    gtk2-engines-pixbuf

  etapa "Instalando pacotes essenciais de escritorio (PT-BR) e Flatpak"
  executar_apt "Aplicativos de escritorio, CUPS, Papirus e Flatpak instalados" install -y \
    flatpak \
    firefox-esr \
    firefox-esr-l10n-pt-br \
    thunderbird \
    thunderbird-l10n-pt-br \
    atril \
    mousepad \
    file-roller \
    unzip \
    unrar-free \
    cups \
    system-config-printer \
    simple-scan \
    fonts-liberation \
    fonts-noto-core \
    papirus-icon-theme

  etapa "Configurando Flathub e instalando ONLYOFFICE"
  info "Adicionando repositorio Flathub..."
  flatpak remote-add --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo >> "$LOG_FILE" 2>&1
  info "Baixando e instalando ONLYOFFICE Desktop Editors (pode levar alguns minutos)..."
  flatpak install -y flathub org.onlyoffice.desktopeditors >> "$LOG_FILE" 2>&1
  ok "ONLYOFFICE instalado via Flatpak"

  etapa "Baixando e instalando o Orchis GTK Theme"
  local TMP_DIR
  TMP_DIR="$(mktemp -d)"
  info "Clonando repositorio Orchis-theme..."
  git clone --depth=1 https://github.com/vinceliuice/Orchis-theme.git "$TMP_DIR/Orchis-theme" >> "$LOG_FILE" 2>&1
  info "Instalando tema Orchis-Light em /usr/share/themes..."
  "$TMP_DIR/Orchis-theme/install.sh" -d /usr/share/themes -t default -c light --tweaks solid >> "$LOG_FILE" 2>&1
  rm -rf "$TMP_DIR"
  ok "Orchis GTK Theme instalado"

  etapa "Configurando LightDM (lista de usuarios + Orchis + Papirus)"
  mkdir -p /etc/lightdm/lightdm.conf.d
  cat > /etc/lightdm/lightdm.conf.d/50-escritorio.conf << 'EOF'
[Seat:*]
greeter-session=lightdm-gtk-greeter
greeter-hide-users=false
EOF

  cat > /etc/lightdm/lightdm-gtk-greeter.conf << 'EOF'
[greeter]
theme-name=Orchis-Light
icon-theme-name=Papirus
font-name=Noto Sans 10
background=#2d3748
user-background=false
show-clock=true
clock-format=%H:%M
indicators=~host;~spacer;~clock;~spacer;~session;~power
EOF
  ok "LightDM configurado com tema Orchis-Light e lista de usuarios visivel"

  etapa "Aplicando visual estilo Windows XP (barra inferior + Orchis + Papirus)"
  mkdir -p "$TARGET_HOME/.config/xfce4/xfconf/xfce-perchannel-xml"

  cat > "$TARGET_HOME/.config/xfce4/xfconf/xfce-perchannel-xml/xsettings.xml" << 'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<channel name="xsettings" version="1.0">
  <property name="Net" type="empty">
    <property name="ThemeName" type="string" value="Orchis-Light"/>
    <property name="IconThemeName" type="string" value="Papirus"/>
    <property name="EnableEventSounds" type="bool" value="true"/>
    <property name="EnableInputFeedbackSounds" type="bool" value="false"/>
  </property>
  <property name="Gtk" type="empty">
    <property name="CursorThemeName" type="string" value="Adwaita"/>
    <property name="FontName" type="string" value="Noto Sans 10"/>
  </property>
</channel>
EOF

  cat > "$TARGET_HOME/.config/xfce4/xfconf/xfce-perchannel-xml/xfwm4.xml" << 'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<channel name="xfwm4" version="1.0">
  <property name="general" type="empty">
    <property name="theme" type="string" value="Orchis-Light"/>
    <property name="title_font" type="string" value="Noto Sans Bold 10"/>
    <property name="button_layout" type="string" value="O|HMC"/>
    <property name="title_alignment" type="string" value="left"/>
  </property>
</channel>
EOF

  cat > "$TARGET_HOME/.config/xfce4/xfconf/xfce-perchannel-xml/xfce4-panel.xml" << 'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<channel name="xfce4-panel" version="1.0">
  <property name="configver" type="int" value="2"/>
  <property name="panels" type="array">
    <value type="int" value="1"/>
    <property name="panel-1" type="empty">
      <property name="position" type="string" value="p=8;x=0;y=0"/>
      <property name="length" type="uint" value="100"/>
      <property name="position-locked" type="bool" value="true"/>
      <property name="size" type="uint" value="36"/>
      <property name="plugin-ids" type="array">
        <value type="int" value="1"/>
        <value type="int" value="2"/>
        <value type="int" value="3"/>
        <value type="int" value="4"/>
        <value type="int" value="5"/>
        <value type="int" value="6"/>
      </property>
    </property>
  </property>
  <property name="plugins" type="empty">
    <property name="plugin-1" type="string" value="whiskermenu"/>
    <property name="plugin-2" type="string" value="tasklist">
      <property name="grouping" type="uint" value="1"/>
    </property>
    <property name="plugin-3" type="string" value="separator">
      <property name="expand" type="bool" value="true"/>
      <property name="style" type="uint" value="0"/>
    </property>
    <property name="plugin-4" type="string" value="systray"/>
    <property name="plugin-5" type="string" value="pulseaudio"/>
    <property name="plugin-6" type="string" value="clock">
      <property name="digital-time-format" type="string" value="%H:%M"/>
    </property>
  </property>
</channel>
EOF

  chown -R "$TARGET_USER:$TARGET_USER" "$TARGET_HOME/.config/xfce4"
  ok "Painel inferior, Orchis-Light e icones Papirus configurados"

  etapa "Habilitando servicos do sistema e limpando cache"
  systemctl enable NetworkManager cups lightdm >> "$LOG_FILE" 2>&1
  systemctl set-default graphical.target >> "$LOG_FILE" 2>&1
  apt-get autoremove --purge -y >> "$LOG_FILE" 2>&1 || true
  apt-get clean >> "$LOG_FILE" 2>&1
  ok "Servicos ativados e cache limpo"

  echo -e "\n${C_VERDE}${C_BOLD}  ╭──────────────────────────────────────────────────────╮"
  echo -e "  │  ✔ INSTALACAO XFCE ESCRITORIO CONCLUIDA!             │"
  echo -e "  │    Reinicie o sistema com: sudo reboot               │"
  echo -e "  ╰──────────────────────────────────────────────────────╯${C_RESET}\n"
}

main "$@"
