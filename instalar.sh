#!/bin/sh
set -e

export DEBIAN_FRONTEND=noninteractive

# Verifica se está rodando como root
if [ "$(id -u)" -ne 0 ]; then
    printf "Erro: Execute este script como root (use su - antes de rodar).\n" >&2
    exit 1
fi

printf "\n=== [1/7] Atualizando repositórios do Debian 13 ===\n"
apt-get update -qq
apt-get upgrade -y -qq

printf "=== [2/7] Configurando idioma e teclado Português do Brasil (pt_BR / ABNT2) ===\n"
apt-get install -y --no-install-recommends \
    locales \
    keyboard-configuration \
    console-setup

sed -i 's/^# *pt_BR.UTF-8/pt_BR.UTF-8/' /etc/locale.gen
locale-gen
update-locale LANG=pt_BR.UTF-8 LANGUAGE=pt_BR:pt:en

cat << 'EOF' > /etc/default/keyboard
XKBMODEL="abnt2"
XKBLAYOUT="br"
XKBVARIANT=""
XKBOPTIONS=""
BACKSPACE="guess"
EOF

setupcon -k --force || true

printf "=== [3/7] Instalando servidor gráfico (Xorg) e Plymouth (BGRT) ===\n"
apt-get install -y --no-install-recommends \
    xserver-xorg-core \
    xserver-xorg-input-all \
    xserver-xorg-video-fbdev \
    xserver-xorg-video-vesa \
    xinit \
    x11-xserver-utils \
    plymouth \
    plymouth-themes

plymouth-set-default-theme bgrt
if [ -f /etc/default/grub ]; then
    sed -i 's/GRUB_CMDLINE_LINUX_DEFAULT=".*"/GRUB_CMDLINE_LINUX_DEFAULT="quiet splash"/' /etc/default/grub
    update-grub
fi
update-initramfs -u

printf "=== [4/7] Instalando Openbox, Tint2, LightDM e ARandR ===\n"
apt-get install -y --no-install-recommends \
    openbox \
    obconf \
    tint2 \
    lightdm \
    lightdm-gtk-greeter \
    accountsservice \
    arandr \
    xdotool

# Configura o LightDM para mostrar a lista de usuários na tela de login
mkdir -p /etc/lightdm/lightdm.conf.d
cat << 'EOF' > /etc/lightdm/lightdm.conf.d/01-usuarios.conf
[Seat:*]
greeter-hide-users=false
EOF

printf "=== [5/7] Instalando rede, navegador e utilitários ===\n"
apt-get install -y --no-install-recommends \
    network-manager \
    network-manager-gnome \
    wpasupplicant \
    wireless-tools \
    chromium \
    chromium-l10n \
    lxterminal \
    pcmanfm \
    gvfs \
    gvfs-backends \
    lxpolkit \
    fonts-dejavu-core \
    papirus-icon-theme

if [ -f /etc/NetworkManager/NetworkManager.conf ]; then
    sed -i 's/managed=false/managed=true/g' /etc/NetworkManager/NetworkManager.conf
fi

systemctl enable NetworkManager
systemctl enable lightdm

printf "=== [6/7] Configurando ambiente gráfico do usuário ===\n"
USUARIO=$(awk -F: '$3 >= 1000 && $3 < 60000 {print $1; exit}' /etc/passwd)

if [ -n "$USUARIO" ]; then
    HOME_DIR=$(eval echo "~$USUARIO")
    mkdir -p "$HOME_DIR/.config/openbox"
    mkdir -p "$HOME_DIR/.config/tint2"

    # Autostart do Openbox
    cat << 'EOF' > "$HOME_DIR/.config/openbox/autostart"
# Inicia o painel Tint2
tint2 &

# Agente de autenticação (montagem de discos e rede)
lxpolkit &

# Ícone do gerenciador de rede na bandeja
nm-applet &
EOF

    # Menu do Openbox em Português do Brasil
    cat << 'EOF' > "$HOME_DIR/.config/openbox/menu.xml"
<?xml version="1.0" encoding="UTF-8"?>
<openbox_menu xmlns="http://openbox.org/3.4/menu">
  <menu id="root-menu" label="Openbox 3">
    <item label="Terminal">
      <action name="Execute"><command>lxterminal</command></action>
    </item>
    <item label="Navegador Web">
      <action name="Execute"><command>chromium</command></action>
    </item>
    <item label="Gerenciador de Arquivos">
      <action name="Execute"><command>pcmanfm</command></action>
    </item>
    <separator />
    <menu id="config-menu" label="Configurações">
      <item label="Resolução de Tela (ARandR)">
        <action name="Execute"><command>arandr</command></action>
      </item>
      <item label="Conexões de Rede">
        <action name="Execute"><command>nm-connection-editor</command></action>
      </item>
      <item label="Aparência do Openbox">
        <action name="Execute"><command>obconf</command></action>
      </item>
      <item label="Configurar Painel (Tint2)">
        <action name="Execute"><command>tint2conf</command></action>
      </item>
      <item label="Recarregar Menu">
        <action name="Reconfigure" />
      </item>
    </menu>
    <separator />
    <item label="Encerrar Sessão">
      <action name="Exit"><prompt>yes</prompt></action>
    </item>
    <item label="Reiniciar">
      <action name="Execute"><command>systemctl reboot</command></action>
    </item>
    <item label="Desligar">
      <action name="Execute"><command>systemctl poweroff</command></action>
    </item>
  </menu>
</openbox_menu>
EOF

    # Painel Tint2 com botão de Menu à esquerda, tarefas, bandeja e relógio
    cat << 'EOF' > "$HOME_DIR/.config/tint2/tint2rc"
# Backgrounds
rounded = 0
border_width = 0
background_color = #1e1e1e 95
border_color = #000000 0

rounded = 4
border_width = 0
background_color = #333333 100
border_color = #000000 0

rounded = 4
border_width = 0
background_color = #2b5b84 100
border_color = #000000 0

# Panel
panel_items = P:TSC
panel_size = 100% 32
panel_margin = 0 0
panel_padding = 6 4 6
panel_background_id = 1
panel_position = bottom center horizontal
panel_layer = top
panel_monitor = all

# Botão de Menu
button = new
button_text = ☰ Menu
button_tooltip = Abrir menu de aplicativos
button_font = DejaVu Sans Bold 10
button_font_color = #ffffff 100
button_background_id = 3
button_padding = 8 2
button_lclick_command = xdotool click 3

# Taskbar
taskbar_mode = single_desktop
taskbar_padding = 4 2 4
taskbar_background_id = 0
taskbar_active_background_id = 2
task_icon = 1
task_text = 1
task_maximum_size = 180 30
task_font = DejaVu Sans 9
task_font_color = #dddddd 100
task_active_font_color = #ffffff 100

# System Tray
systray_padding = 4 2 6
systray_background_id = 0
systray_icon_size = 18

# Clock
time1_format = %H:%M
time2_format = %d/%m/%Y
time1_font = DejaVu Sans Bold 9
time2_font = DejaVu Sans 8
clock_font_color = #ffffff 100
clock_padding = 6 2
clock_background_id = 0
EOF

    chown -R "$USUARIO":"$USUARIO" "$HOME_DIR/.config"
    printf "=== Perfil configurado com sucesso para: %s ===\n" "$USUARIO"
fi

printf "=== [7/7] Limpando cache de pacotes ===\n"
apt-get autoremove -y -qq
apt-get clean

printf "\n=================================================================\n"
printf "Instalação concluída!\n"
printf "Reinicie o sistema digitando: reboot\n"
printf "=================================================================\n"
