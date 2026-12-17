#!/bin/sh
# ==============================================================================
# Debian 13 (trixie) + XFCE mínimo, visual Windows XP em tema escuro
# Uso (como root):  curl -fsSL URL_DO_SCRIPT | sh
# Escolher usuário: curl -fsSL URL_DO_SCRIPT | USUARIO=joao sh
# ==============================================================================
set -e

main() {

export DEBIAN_FRONTEND=noninteractive
export PATH="/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"

TEMA_GTK="Arc-Dark"
TEMA_ICONES="Papirus-Dark"
WALLPAPER="/usr/share/images/desktop-base/default"

# ==============================================================================
# BLOCO 0: VERIFICAÇÕES
# ==============================================================================
if [ "$(id -u)" -ne 0 ]; then
    printf "Erro: Execute este script como root (use 'su -' antes de rodar).\n" >&2
    exit 1
fi

. /etc/os-release
if [ "${ID:-}" != "debian" ] || [ "${VERSION_ID:-}" != "13" ]; then
    printf "Erro: este script foi feito para o Debian 13. Detectado: %s\n" "${PRETTY_NAME:-desconhecido}" >&2
    exit 1
fi

if [ -z "${USUARIO:-}" ]; then
    USUARIO=$(awk -F: '$3 >= 1000 && $3 < 60000 {print $1; exit}' /etc/passwd)
fi
if [ -z "$USUARIO" ] || ! id "$USUARIO" >/dev/null 2>&1; then
    printf "Erro: nenhum usuário comum válido encontrado. Crie um com 'adduser nome'.\n" >&2
    exit 1
fi
HOME_DIR=$(getent passwd "$USUARIO" | cut -d: -f6)
GRUPO=$(id -gn "$USUARIO")
printf "O ambiente será configurado para o usuário: %s\n" "$USUARIO"


# ==============================================================================
# BLOCO 1: REPOSITÓRIOS E ATUALIZAÇÃO
# ==============================================================================
printf "\n=== [1/8] Configurando repositórios e atualizando o sistema ===\n"
COMP="main contrib non-free non-free-firmware"

if [ -f /etc/apt/sources.list ]; then
    cp -n /etc/apt/sources.list /etc/apt/sources.list.bak || true
    sed -i -E '/^deb(-src)? +cdrom:/s/^/# /' /etc/apt/sources.list
    sed -i -E "/^deb(-src)? .*(deb\.debian\.org|security\.debian\.org|ftp\.[a-z.]*debian\.org).* trixie/s/ main.*$/ $COMP/" /etc/apt/sources.list
fi
if [ -f /etc/apt/sources.list.d/debian.sources ]; then
    sed -i -E "s/^Components:.*/Components: $COMP/" /etc/apt/sources.list.d/debian.sources
fi
if ! grep -rqsE '^(deb .*https?://.* trixie |URIs: *https?://)' /etc/apt/sources.list /etc/apt/sources.list.d/; then
    cat >> /etc/apt/sources.list << EOF
deb http://deb.debian.org/debian trixie $COMP
deb http://deb.debian.org/debian trixie-updates $COMP
deb http://security.debian.org/debian-security trixie-security $COMP
EOF
fi

apt-get update
apt-get upgrade -y


# ==============================================================================
# BLOCO 2: IDIOMA pt_BR TOTAL E TECLADO ABNT2
# ==============================================================================
printf "\n=== [2/8] Configurando idioma pt_BR.UTF-8 completo e teclado ABNT2 ===\n"
apt-get install -y --no-install-recommends \
    locales keyboard-configuration console-setup hunspell-pt-br

sed -i 's/^# *pt_BR.UTF-8/pt_BR.UTF-8/' /etc/locale.gen
locale-gen pt_BR.UTF-8
update-locale LANG=pt_BR.UTF-8 LC_ALL=pt_BR.UTF-8 LANGUAGE=pt_BR:pt:en

cat > /etc/default/locale << 'EOF'
LANG=pt_BR.UTF-8
LC_ALL=pt_BR.UTF-8
LANGUAGE=pt_BR:pt:en
EOF

cat > /etc/environment << 'EOF'
LANG=pt_BR.UTF-8
LC_ALL=pt_BR.UTF-8
LANGUAGE=pt_BR:pt:en
EOF

cat > /etc/default/keyboard << 'EOF'
XKBMODEL="abnt2"
XKBLAYOUT="br"
XKBVARIANT=""
XKBOPTIONS=""
BACKSPACE="guess"
EOF
setupcon -k --force || true


# ==============================================================================
# BLOCO 3: DETECÇÃO DE HARDWARE (CPU/GPU) E DRIVERS
# ==============================================================================
printf "\n=== [3/8] Detectando processador e placa de vídeo ===\n"
apt-get install -y --no-install-recommends \
    pciutils xserver-xorg xserver-xorg-input-libinput x11-xserver-utils xinit \
    libgl1-mesa-dri dbus-x11 dbus-user-session libpam-systemd polkitd pkexec \
    systemd-timesyncd ca-certificates curl sudo \
    firmware-linux firmware-misc-nonfree firmware-iwlwifi firmware-realtek \
    firmware-atheros firmware-brcm80211 firmware-amd-graphics firmware-sof-signed \
    plymouth plymouth-themes desktop-base

CPU_MODEL=$(awk -F: '/model name/ {print $2; exit}' /proc/cpuinfo | sed 's/^ *//')
printf " -> Processador detectado: %s\n" "${CPU_MODEL:-desconhecido}"
if grep -q GenuineIntel /proc/cpuinfo; then
    apt-get install -y --no-install-recommends intel-microcode
elif grep -q AuthenticAMD /proc/cpuinfo; then
    apt-get install -y --no-install-recommends amd64-microcode
fi

GPU_INFO=$(lspci -nn | grep -iE 'vga|3d|display' || true)
printf " -> Placa(s) de vídeo detectada(s):\n%s\n" "${GPU_INFO:-Nenhuma detectada via PCI}"

if echo "$GPU_INFO" | grep -iq 'nvidia'; then
    apt-get install -y --no-install-recommends \
        linux-headers-$(uname -r) nvidia-driver nvidia-settings mesa-vulkan-drivers || true
fi
if echo "$GPU_INFO" | grep -iqE 'amd|ati|radeon'; then
    apt-get install -y --no-install-recommends \
        firmware-amd-graphics mesa-vulkan-drivers mesa-va-drivers libglx-mesa0
fi
if echo "$GPU_INFO" | grep -iq 'intel'; then
    apt-get install -y --no-install-recommends \
        intel-media-va-driver-non-free mesa-vulkan-drivers libglx-mesa0
fi

if [ -f /etc/default/grub ]; then
    if ! grep -Eq '^GRUB_CMDLINE_LINUX_DEFAULT=.*splash' /etc/default/grub; then
        sed -i -E 's/^GRUB_CMDLINE_LINUX_DEFAULT="(.*)"/GRUB_CMDLINE_LINUX_DEFAULT="\1 splash"/' /etc/default/grub
    fi
    update-grub
fi

if plymouth-set-default-theme --list | grep -qx ceratopsian; then
    plymouth-set-default-theme -R ceratopsian
else
    plymouth-set-default-theme -R spinner
fi


# ==============================================================================
# BLOCO 4: XFCE MÍNIMO, TEMAS GLOBAIS (PAPIRUS) E LIGHTDM
# ==============================================================================
printf "\n=== [4/8] Instalando XFCE, temas e LightDM ===\n"
apt-get install -y --no-install-recommends \
    xfce4-session xfwm4 xfdesktop4 xfce4-settings xfce4-panel xfconf \
    xfce4-whiskermenu-plugin xfce4-pulseaudio-plugin \
    xfce4-power-manager xfce4-power-manager-plugins upower \
    xfce4-notifyd xfce4-terminal xfce4-taskmanager \
    picom lxpolkit arc-theme papirus-icon-theme hicolor-icon-theme \
    librsvg2-common fonts-dejavu-core fonts-liberation \
    xdg-user-dirs xdg-utils desktop-file-utils at-spi2-core \
    lightdm lightdm-gtk-greeter accountsservice

mkdir -p /etc/gtk-3.0 /etc/xdg/gtk-3.0
cat > /etc/gtk-3.0/settings.ini << EOF
[Settings]
gtk-theme-name=$TEMA_GTK
gtk-icon-theme-name=$TEMA_ICONES
gtk-font-name=DejaVu Sans 10
gtk-application-prefer-dark-theme=1
EOF
cp /etc/gtk-3.0/settings.ini /etc/xdg/gtk-3.0/settings.ini

cat > /etc/gtkrc << EOF
gtk-theme-name="$TEMA_GTK"
gtk-icon-theme-name="$TEMA_ICONES"
gtk-font-name="DejaVu Sans 10"
EOF

gtk-update-icon-cache -f /usr/share/icons/Papirus-Dark || true


# ==============================================================================
# BLOCO 5: REDE, BLUETOOTH, ÁUDIO, IMPRESSÃO, PROGRAMAS, FLATPAK E ONLYOFFICE
# ==============================================================================
printf "\n=== [5/8] Instalando rede, Bluetooth, programas, Flatpak e OnlyOffice ===\n"
# Removido 'arandr' para manter apenas o gerenciador de telas padrão do XFCE
apt-get install -y --no-install-recommends \
    network-manager network-manager-gnome wpasupplicant iw \
    bluez blueman libspa-0.2-bluetooth \
    pipewire-audio pavucontrol rtkit alsa-utils \
    cups cups-filters cups-pk-helper system-config-printer printer-driver-all \
    ipp-usb avahi-daemon libnss-mdns \
    thunar thunar-volman thunar-archive-plugin tumbler \
    gvfs gvfs-backends gvfs-fuse \
    firefox-esr firefox-esr-l10n-pt-br \
    hardinfo2 fastfetch \
    xarchiver zip unzip 7zip unrar bzip2 xz-utils zstd lz4 lzip lzop arj cabextract \
    gnome-disk-utility udisks2 ntfs-3g exfatprogs dosfstools \
    btrfs-progs xfsprogs f2fs-tools hfsprogs \
    flatpak xdg-desktop-portal-gtk

# Remove duplicatas na aba "Configurações" do menu e oculta preferências do painel
mkdir -p /usr/local/share/applications
for app in \
    panel-preferences.desktop \
    nm-connection-editor.desktop \
    blueman-manager.desktop \
    system-config-printer.desktop \
    org.gnome.DiskUtility.desktop \
    pavucontrol.desktop \
    xfce4-power-manager-settings.desktop; do
    if [ -f "/usr/share/applications/$app" ]; then
        cp "/usr/share/applications/$app" "/usr/local/share/applications/$app"
        if [ "$app" = "panel-preferences.desktop" ]; then
            sed -i '/^NoDisplay=/d' "/usr/local/share/applications/$app"
            printf "\nNoDisplay=true\n" >> "/usr/local/share/applications/$app"
        else
            # Remove a categoria Settings; quando o app já pertence a outra categoria
            sed -i -E 's/(^Categories=.*)Settings;/\1/g' "/usr/local/share/applications/$app"
        fi
    fi
done
update-desktop-database /usr/local/share/applications || true

flatpak remote-add --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo
if ! flatpak install -y --noninteractive flathub org.onlyoffice.desktopeditors; then
    AVISO_OFFICE=1
fi

mkdir -p /etc/lightdm/lightdm.conf.d /etc/lightdm/lightdm-gtk-greeter.conf.d
cat > /etc/lightdm/lightdm.conf.d/90-xfce-xp.conf << 'EOF'
[Seat:*]
greeter-session=lightdm-gtk-greeter
greeter-hide-users=false
greeter-show-manual-login=false
user-session=xfce
EOF

cat > /etc/lightdm/lightdm-gtk-greeter.conf.d/90-xfce-xp.conf << EOF
[greeter]
theme-name=$TEMA_GTK
icon-theme-name=$TEMA_ICONES
font-name=DejaVu Sans 10
background=$WALLPAPER
user-background=false
EOF

mkdir -p /var/lib/lightdm/.cache/lightdm-gtk-greeter
printf '[greeter]\nlast-user=%s\nlast-session=xfce\n' "$USUARIO" \
    > /var/lib/lightdm/.cache/lightdm-gtk-greeter/state
chown -R lightdm:lightdm /var/lib/lightdm/.cache


# ==============================================================================
# BLOCO 6: BLOQUEIO TOTAL DA BARRA DE TAREFAS (KIOSK)
# ==============================================================================
printf "\n=== [6/8] Bloqueando edição e botão direito da barra de tarefas ===\n"
mkdir -p /etc/xdg/xfce4/kiosk
cat > /etc/xdg/xfce4/kiosk/kioskrc << 'EOF'
[xfce4-panel]
CustomizePanel=NONE
EOF


# ==============================================================================
# BLOCO 7: PERFIL DO USUÁRIO (VISUAL WINDOWS XP)
# ==============================================================================
printf "\n=== [7/8] Configurando o XFCE de %s ===\n" "$USUARIO"
usermod -aG sudo,video,input,audio,lpadmin,bluetooth "$USUARIO"

CFG="$HOME_DIR/.config"
XML="$CFG/xfce4/xfconf/xfce-perchannel-xml"
if [ -d "$CFG/xfce4" ]; then
    mv "$CFG/xfce4" "$CFG/xfce4.bak.$(date +%Y%m%d-%H%M%S)"
fi
mkdir -p "$XML" "$CFG/xfce4/panel/launcher-4" "$CFG/xfce4/panel/launcher-5" \
    "$CFG/autostart" "$CFG/picom" "$CFG/gtk-3.0" "$HOME_DIR/.local/bin"

cat > "$HOME_DIR/.xprofile" << 'EOF'
export LANG=pt_BR.UTF-8
export LC_ALL=pt_BR.UTF-8
export LANGUAGE=pt_BR:pt:en
EOF

cat > "$CFG/gtk-3.0/settings.ini" << EOF
[Settings]
gtk-theme-name=$TEMA_GTK
gtk-icon-theme-name=$TEMA_ICONES
gtk-font-name=DejaVu Sans 10
gtk-application-prefer-dark-theme=1
EOF

# --- 7.1: Tema, ícones e fonte ---
cat > "$XML/xsettings.xml" << EOF
<?xml version="1.0" encoding="UTF-8"?>
<channel name="xsettings" version="1.0">
  <property name="Net" type="empty">
    <property name="ThemeName" type="string" value="$TEMA_GTK"/>
    <property name="IconThemeName" type="string" value="$TEMA_ICONES"/>
  </property>
  <property name="Gtk" type="empty">
    <property name="FontName" type="string" value="DejaVu Sans 10"/>
  </property>
</channel>
EOF

# --- 7.2: Janelas ---
cat > "$XML/xfwm4.xml" << EOF
<?xml version="1.0" encoding="UTF-8"?>
<channel name="xfwm4" version="1.0">
  <property name="general" type="empty">
    <property name="theme" type="string" value="$TEMA_GTK"/>
    <property name="button_layout" type="string" value="O|HMC"/>
    <property name="title_alignment" type="string" value="left"/>
    <property name="use_compositing" type="bool" value="false"/>
    <property name="workspace_count" type="int" value="1"/>
  </property>
</channel>
EOF

# --- 7.3: Ícones da área de trabalho ---
cat > "$XML/xfce4-desktop.xml" << 'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<channel name="xfce4-desktop" version="1.0">
  <property name="desktop-icons" type="empty">
    <property name="style" type="int" value="2"/>
    <property name="file-icons" type="empty">
      <property name="show-home" type="bool" value="true"/>
      <property name="show-filesystem" type="bool" value="true"/>
      <property name="show-trash" type="bool" value="true"/>
      <property name="show-removable" type="bool" value="true"/>
    </property>
  </property>
</channel>
EOF

# --- 7.4: Barra de tarefas (travada com locked="true" + kioskrc) ---
cat > "$XML/xfce4-panel.xml" << 'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<channel name="xfce4-panel" version="1.0" locked="*" unlocked="root">
  <property name="configver" type="int" value="2"/>
  <property name="panels" type="array">
    <value type="int" value="1"/>
    <property name="dark-mode" type="bool" value="true"/>
    <property name="panel-1" type="empty">
      <property name="position" type="string" value="p=8;x=0;y=0"/>
      <property name="position-locked" type="bool" value="true"/>
      <property name="length" type="double" value="100"/>
      <property name="size" type="uint" value="32"/>
      <property name="icon-size" type="uint" value="22"/>
      <property name="plugin-ids" type="array">
        <value type="int" value="1"/>
        <value type="int" value="2"/>
        <value type="int" value="3"/>
        <value type="int" value="4"/>
        <value type="int" value="5"/>
        <value type="int" value="6"/>
        <value type="int" value="7"/>
        <value type="int" value="8"/>
        <value type="int" value="9"/>
        <value type="int" value="10"/>
        <value type="int" value="11"/>
        <value type="int" value="12"/>
      </property>
    </property>
  </property>
  <property name="plugins" type="empty">
    <property name="plugin-1" type="string" value="whiskermenu"/>
    <property name="plugin-2" type="string" value="separator"/>
    <property name="plugin-3" type="string" value="showdesktop"/>
    <property name="plugin-4" type="string" value="launcher">
      <property name="items" type="array">
        <value type="string" value="firefox-esr.desktop"/>
      </property>
    </property>
    <property name="plugin-5" type="string" value="launcher">
      <property name="items" type="array">
        <value type="string" value="thunar.desktop"/>
      </property>
    </property>
    <property name="plugin-6" type="string" value="separator">
      <property name="style" type="uint" value="2"/>
    </property>
    <property name="plugin-7" type="string" value="tasklist">
      <property name="show-labels" type="bool" value="true"/>
      <property name="grouping" type="uint" value="0"/>
      <property name="flat-buttons" type="bool" value="false"/>
      <property name="show-handle" type="bool" value="false"/>
    </property>
    <property name="plugin-8" type="string" value="separator">
      <property name="expand" type="bool" value="true"/>
      <property name="style" type="uint" value="0"/>
    </property>
    <property name="plugin-9" type="string" value="systray">
      <property name="square-icons" type="bool" value="true"/>
    </property>
    <property name="plugin-10" type="string" value="pulseaudio">
      <property name="enable-keyboard-shortcuts" type="bool" value="true"/>
      <property name="mixer-command" type="string" value="pavucontrol"/>
    </property>
    <property name="plugin-11" type="string" value="power-manager-plugin"/>
    <property name="plugin-12" type="string" value="clock">
      <property name="mode" type="uint" value="2"/>
      <property name="digital-layout" type="uint" value="3"/>
      <property name="digital-time-format" type="string" value="%H:%M"/>
      <property name="tooltip-format" type="string" value="%A, %d de %B de %Y"/>
    </property>
  </property>
</channel>
EOF

# Configuração detalhada do Whisker Menu (plugin-1)
cat > "$CFG/xfce4/panel/whiskermenu-1.rc" << 'EOF'
favorites=firefox-esr.desktop,thunar.desktop,xfce4-terminal.desktop
button-title=
button-icon=distributor-logo-debian
show-button-title=false
show-button-icon=true
view-mode=2
launcher-show-name=true
launcher-show-description=true
launcher-show-tooltip=true
hover-switch-category=true
category-show-name=true
position-search-alternate=true
position-categories-alternate=true
position-commands-alternate=false
display-recent=false
EOF

cp /usr/share/applications/firefox-esr.desktop "$CFG/xfce4/panel/launcher-4/"
cp /usr/share/applications/thunar.desktop "$CFG/xfce4/panel/launcher-5/"

# --- 7.5: Picom ---
if systemd-detect-virt --vm --quiet; then
    BACKEND="xrender"
else
    BACKEND="glx"
fi

cat > "$CFG/picom/picom.conf" << EOF
backend = "$BACKEND";
vsync = true;
corner-radius = 8;
detect-rounded-corners = true;
detect-client-opacity = true;
shadow = true;
shadow-radius = 10;
shadow-opacity = 0.35;
shadow-offset-x = -8;
shadow-offset-y = -8;
fading = false;

rounded-corners-exclude = [
  "window_type = 'dock'",
  "window_type = 'desktop'",
  "fullscreen"
];
shadow-exclude = [
  "window_type = 'dock'",
  "window_type = 'desktop'",
  "_GTK_FRAME_EXTENTS@"
];
EOF

cat > "$CFG/autostart/picom.desktop" << EOF
[Desktop Entry]
Type=Application
Name=Picom
Exec=picom --config "$CFG/picom/picom.conf"
OnlyShowIn=XFCE;
EOF

cat > "$CFG/autostart/lxpolkit.desktop" << 'EOF'
[Desktop Entry]
Type=Application
Name=Agente de autenticação
Exec=lxpolkit
OnlyShowIn=XFCE;
EOF

# --- 7.6: Papel de parede inicial ---
cat > "$HOME_DIR/.local/bin/wallpaper-inicial.sh" << EOF
#!/bin/sh
sleep 4
for m in \$(xrandr --query | awk '/ connected/ {print \$1}'); do
    base="/backdrop/screen0/monitor\$m/workspace0"
    xfconf-query -c xfce4-desktop -p "\$base/last-image" -n -t string -s "$WALLPAPER"
    xfconf-query -c xfce4-desktop -p "\$base/image-style" -n -t int -s 5
done
rm -f "$CFG/autostart/wallpaper-inicial.desktop"
EOF
chmod +x "$HOME_DIR/.local/bin/wallpaper-inicial.sh"

cat > "$CFG/autostart/wallpaper-inicial.desktop" << EOF
[Desktop Entry]
Type=Application
Name=Papel de parede inicial
Exec="$HOME_DIR/.local/bin/wallpaper-inicial.sh"
OnlyShowIn=XFCE;
EOF

chown -R "$USUARIO:$GRUPO" "$CFG" "$HOME_DIR/.local" "$HOME_DIR/.xprofile"
su - "$USUARIO" -c "LANG=pt_BR.UTF-8 xdg-user-dirs-update --force" || true


# ==============================================================================
# BLOCO 8: SERVIÇOS, REDE E LIMPEZA
# ==============================================================================
printf "\n=== [8/8] Ativando serviços e limpando ===\n"

IFACES=/etc/network/interfaces
if [ -f "$IFACES" ]; then
    if grep -Eq '^[[:space:]]*iface .* static' "$IFACES"; then
        AVISO_REDE=1
    else
        cp -n "$IFACES" "$IFACES.bak" || true
        cat > "$IFACES" << 'EOF'
source /etc/network/interfaces.d/*

auto lo
iface lo inet loopback
EOF
    fi
fi

systemctl enable NetworkManager bluetooth lightdm cups avahi-daemon systemd-timesyncd
systemctl set-default graphical.target

apt-get autoremove -y
apt-get clean

printf "\n=================================================================\n"
printf "Instalação concluída! Reinicie com: reboot\n"
if [ -n "${AVISO_OFFICE:-}" ]; then
    printf "AVISO: o OnlyOffice falhou. Depois do reboot, rode:\n"
    printf "  flatpak install flathub org.onlyoffice.desktopeditors\n"
fi
if [ -n "${AVISO_REDE:-}" ]; then
    printf "AVISO: IP fixo detectado, %s não foi alterado.\n" "$IFACES"
fi
printf "=================================================================\n"

}

main "$@" </dev/null
