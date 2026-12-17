#!/usr/bin/env bash
# ==============================================================================
# Script de pós-instalação Debian Mínimo -> Escritório (XFCE)
# Visual inspirado no layout clássico do Windows XP (Orchis + Papirus)
# Suíte Office: ONLYOFFICE via Flatpak (Flathub)
# ==============================================================================

set -euo pipefail

# Verifica se está rodando como root
if [[ "$EUID" -ne 0 ]]; then
    echo "Execute este script como root (ou com sudo)."
    exit 1
fi

# Descobre o usuário padrão que chamou o sudo (para aplicar as configurações visuais)
TARGET_USER="${SUDO_USER:-$(id -un 1000 2>/dev/null || echo "")}"
if [[ -z "$TARGET_USER" ]]; then
    read -rp "Digite o nome do usuário de escritório para aplicar o visual: " TARGET_USER
fi
TARGET_HOME="$(eval echo ~"$TARGET_USER")"

echo ">>> [1/7] Atualizando repositórios e o sistema..."
apt-get update && apt-get upgrade -y

echo ">>> [2/7] Instalando XFCE mínimo, LightDM e servidor gráfico..."
apt-get install -y --no-install-recommends \
    xorg \
    xfce4 \
    xfce4-goodies \
    xfce4-whiskermenu-plugin \
    lightdm \
    lightdm-gtk-greeter \
    network-manager \
    network-manager-gnome \
    pulseaudio \
    pavucontrol \
    gvfs-backends \
    policykit-1-gnome \
    dbus-x11 \
    git \
    curl \
    wget \
    sassc \
    gtk2-engines-murrine \
    gtk2-engines-pixbuf

echo ">>> [3/7] Instalando pacotes essenciais de escritório (PT-BR) e Flatpak..."
apt-get install -y \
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

echo ">>> [4/7] Configurando Flathub e instalando ONLYOFFICE..."
flatpak remote-add --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo
flatpak install -y flathub org.onlyoffice.desktopeditors

echo ">>> [5/7] Baixando e instalando o Orchis GTK Theme..."
TMP_DIR="$(mktemp -d)"
git clone --depth=1 https://github.com/vinceliuice/Orchis-theme.git "$TMP_DIR/Orchis-theme"
"$TMP_DIR/Orchis-theme/install.sh" -d /usr/share/themes -t default -c light --tweaks solid
rm -rf "$TMP_DIR"

echo ">>> [6/7] Configurando LightDM (lista de usuários + tema Orchis + Papirus)..."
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

echo ">>> Habilitando serviços essenciais..."
systemctl enable NetworkManager
systemctl enable cups
systemctl enable lightdm

echo ">>> [7/7] Aplicando visual estilo Windows XP (barra inferior + Orchis + Papirus)..."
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

cat > "$TARGET_HOME/.config/xfce4/xfce-perchannel-xml/xfce4-panel.xml" << 'EOF'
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

# Garante o caminho correto da pasta xfconf
mkdir -p "$TARGET_HOME/.config/xfce4/xfconf/xfce-perchannel-xml"
mv "$TARGET_HOME/.config/xfce4/xfce-perchannel-xml/xfce4-panel.xml" "$TARGET_HOME/.config/xfce4/xfconf/xfce-perchannel-xml/xfce4-panel.xml"
rmdir "$TARGET_HOME/.config/xfce4/xfce-perchannel-xml" 2>/dev/null || true

# Ajusta permissões do usuário
chown -R "$TARGET_USER:$TARGET_USER" "$TARGET_HOME/.config/xfce4"

echo "=================================================================="
echo " Instalação concluída com sucesso!"
echo " ONLYOFFICE instalado via Flatpak (Flathub)."
echo " Reinicie o computador com: sudo reboot"
echo "=================================================================="
