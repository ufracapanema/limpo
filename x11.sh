#!/bin/sh
set -e

export DEBIAN_FRONTEND=noninteractive

# ==============================================================================
# BLOCO 0: VERIFICAÇÃO DE PRIVILÉGIOS (ROOT)
# ==============================================================================
if [ "$(id -u)" -ne 0 ]; then
    printf "Erro: Execute este script como root (use 'su -' antes de rodar).\n" >&2
    exit 1
fi


# ==============================================================================
# BLOCO 1: ATUALIZAÇÃO DO SISTEMA E REPOSITÓRIOS (DEBIAN 13)
# ==============================================================================
printf "\n=== [1/7] Atualizando repositórios e pacotes base ===\n"
apt-get update -qq
apt-get upgrade -y -qq


# ==============================================================================
# BLOCO 2: IDIOMA PORTUGUÊS DO BRASIL (pt_BR) E TECLADO ABNT2
# ==============================================================================
printf "=== [2/7] Configurando idioma pt_BR.UTF-8 e teclado ABNT2 ===\n"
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


# ==============================================================================
# BLOCO 3: SERVIDOR XORG, SESSÃO E TELA DE BOOT (PLYMOUTH + BGRT)
# ==============================================================================
printf "=== [3/7] Instalando Xorg mínimo, sessão e Plymouth (BGRT) ===\n"
apt-get install -y --no-install-recommends \
    xserver-xorg-core \
    xserver-xorg-input-libinput \
    x11-xserver-utils \
    xinit \
    libgl1-mesa-dri \
    dbus-x11 \
    dbus-user-session \
    libpam-systemd \
    polkitd \
    plymouth \
    plymouth-themes

plymouth-set-default-theme bgrt
if [ -f /etc/default/grub ]; then
    sed -i 's/GRUB_CMDLINE_LINUX_DEFAULT=".*"/GRUB_CMDLINE_LINUX_DEFAULT="quiet splash"/' /etc/default/grub
    update-grub
fi
update-initramfs -u


# ==============================================================================
# BLOCO 4: GERENCIADOR DE JANELAS (OPENBOX), PAINEL, MENU, RESOLUÇÃO E LOGIN
# ==============================================================================
printf "=== [4/7] Instalando Openbox, Tint2, Rofi, LXRandR e LightDM ===\n"
apt-get install -y --no-install-recommends \
    openbox \
    obconf \
    tint2 \
    rofi \
    lxrandr \
    menu-xdg \
    desktop-file-utils \
    xdg-user-dirs \
    lightdm \
    lightdm-gtk-greeter \
    accountsservice


# ==============================================================================
# BLOCO 5: REDE, ÁUDIO, APPS BASE, ENERGIA, FLATPAK/FLATHUB, ONLYOFFICE E LIGHTDM
# ==============================================================================
printf "=== [5/7] Instalando rede, áudio, Chromium, temas, Xarchiver, discos, energia e Flatpak ===\n"
apt-get install -y --no-install-recommends \
    network-manager \
    network-manager-gnome \
    wpasupplicant \
    wireless-tools \
    chromium \
    chromium-l10n \
    lxterminal \
    pcmanfm \
    desktop-base \
    gvfs \
    gvfs-backends \
    gvfs-fuse \
    udisks2 \
    ntfs-3g \
    exfatprogs \
    dosfstools \
    xarchiver \
    unzip \
    zip \
    p7zip-full \
    unrar-free \
    xz-utils \
    bzip2 \
    zstd \
    alsa-utils \
    volumeicon-alsa \
    pavucontrol \
    xfce4-power-manager \
    upower \
    flatpak \
    lxpolkit \
    fonts-dejavu-core \
    orchis-gtk-theme \
    papirus-icon-theme \
    hicolor-icon-theme \
    librsvg2-common \
    gtk2-engines-murrine \
    curl \
    sudo

# Configura o repositório Flathub e instala o OnlyOffice Desktop Editors
printf "=== Configurando Flathub e instalando OnlyOffice ===\n"
flatpak remote-add --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo
flatpak install -y --noninteractive flathub org.onlyoffice.desktopeditors

# Habilita gerenciamento total das interfaces pelo NetworkManager
if [ -f /etc/NetworkManager/NetworkManager.conf ]; then
    sed -i 's/managed=false/managed=true/g' /etc/NetworkManager/NetworkManager.conf
fi

# Configura o LightDM: greeter GTK, lista de usuários visível, sessão Openbox e tema escuro
mkdir -p /etc/lightdm/lightdm.conf.d
cat << 'EOF' > /etc/lightdm/lightdm.conf.d/01-openbox.conf
[Seat:*]
greeter-session=lightdm-gtk-greeter
greeter-hide-users=false
user-session=openbox
EOF

cat << 'EOF' > /etc/lightdm/lightdm-gtk-greeter.conf
[greeter]
theme-name=Orchis-Dark
icon-theme-name=Papirus-Dark
font-name=DejaVu Sans 10
background=/usr/share/images/desktop-base/default
EOF

systemctl set-default graphical.target
systemctl enable NetworkManager
systemctl enable lightdm


# ==============================================================================
# BLOCO 6: CONFIGURAÇÃO DO PERFIL DO USUÁRIO (OPENBOX, TEMAS, MENU E PAINEL)
# ==============================================================================
printf "=== [6/7] Configurando ambiente Openbox do usuário ===\n"
USUARIO=$(awk -F: '$3 >= 1000 && $3 < 60000 {print $1; exit}' /etc/passwd)

if [ -n "$USUARIO" ]; then
    HOME_DIR=$(eval echo "~$USUARIO")

    # Adiciona usuário aos grupos sudo, video, input e audio
    usermod -aG sudo,video,input,audio "$USUARIO"

    # --- SUB-BLOCO 6.1: Diretórios, scripts auxiliares e pastas padrão pt_BR ---
    mkdir -p "$HOME_DIR/.config/openbox"
    mkdir -p "$HOME_DIR/.config/tint2"
    mkdir -p "$HOME_DIR/.config/rofi"
    mkdir -p "$HOME_DIR/.config/gtk-3.0"
    mkdir -p "$HOME_DIR/.config/gtk-4.0"
    mkdir -p "$HOME_DIR/.config/pcmanfm/default"
    mkdir -p "$HOME_DIR/.local/share/applications"
    mkdir -p "$HOME_DIR/.local/bin"

    cat << 'EOF' > "$HOME_DIR/.config/pcmanfm/default/desktop-items-0.conf"
[*]
wallpaper_mode=crop
wallpaper=/usr/share/images/desktop-base/default
desktop_bg=#1e1e1e
EOF

    # Menu de energia via Rofi (Sair / Reiniciar / Desligar)
    cat << 'EOF' > "$HOME_DIR/.local/bin/powermenu.sh"
#!/bin/sh
OPCAO=$(printf "Encerrar Sessão\nReiniciar\nDesligar" | rofi -dmenu -i -p "Energia" -location 3 -anchor 3 -x-offset -4 -y-offset -38 -width 200 -lines 3)
case "$OPCAO" in
    "Encerrar Sessão") openbox --exit ;;
    "Reiniciar") systemctl reboot ;;
    "Desligar") systemctl poweroff ;;
esac
EOF
    chmod +x "$HOME_DIR/.local/bin/powermenu.sh"

    su - "$USUARIO" -c "LANG=pt_BR.UTF-8 xdg-user-dirs-update --force" || true

    # --- SUB-BLOCO 6.2: Temas GTK 2, GTK 3 e GTK 4 (Orchis-Dark + Papirus-Dark) ---
    cat << 'EOF' > "$HOME_DIR/.config/gtk-3.0/settings.ini"
[Settings]
gtk-theme-name=Orchis-Dark
gtk-icon-theme-name=Papirus-Dark
gtk-fallback-icon-theme=Papirus
gtk-font-name=DejaVu Sans 10
gtk-application-prefer-dark-theme=1
EOF
    cp "$HOME_DIR/.config/gtk-3.0/settings.ini" "$HOME_DIR/.config/gtk-4.0/settings.ini"

    cat << 'EOF' > "$HOME_DIR/.gtkrc-2.0"
gtk-theme-name="Orchis-Dark"
gtk-icon-theme-name="Papirus-Dark"
gtk-fallback-icon-theme="Papirus"
gtk-font-name="DejaVu Sans 10"
EOF

    if ! grep -q "export GTK_THEME=Orchis-Dark" "$HOME_DIR/.profile" 2>/dev/null; then
        cat << 'EOF' >> "$HOME_DIR/.profile"

# Tema visual padrão
export GTK_THEME=Orchis-Dark
EOF
    fi

    # --- SUB-BLOCO 6.3: Autostart do Openbox ---
    cat << 'EOF' > "$HOME_DIR/.config/openbox/autostart"
# Garante teclado ABNT2 na sessão Xorg
setxkbmap -model abnt2 -layout br &

# Papel de parede oficial do Debian e ícones via PCManFM
pcmanfm --desktop &

# Inicia o painel inferior Tint2
tint2 &

# Agente de autenticação (montagem de discos e rede)
lxpolkit &

# Controle de energia e ícone de bateria (se houver)
xfce4-power-manager &

# Controlador de volume na bandeja do Tint2
volumeicon &

# Ícone do gerenciador de rede na bandeja
nm-applet &
EOF

    # --- SUB-BLOCO 6.4: Menu de clique direito do Openbox (pt_BR) ---
    cat << 'EOF' > "$HOME_DIR/.config/openbox/menu.xml"
<?xml version="1.0" encoding="UTF-8"?>
<openbox_menu>
  <menu id="root-menu" label="Menu">
    <item label="Terminal">
      <action name="Execute"><command>lxterminal</command></action>
    </item>
    <item label="Navegador Web">
      <action name="Execute"><command>chromium</command></action>
    </item>
    <item label="OnlyOffice">
      <action name="Execute"><command>flatpak run org.onlyoffice.desktopeditors</command></action>
    </item>
    <item label="Gerenciador de Arquivos">
      <action name="Execute"><command>pcmanfm</command></action>
    </item>
    <item label="Compactador (Xarchiver)">
      <action name="Execute"><command>xarchiver</command></action>
    </item>
    <separator />
    <menu id="config-menu" label="Configurações">
      <item label="Resolução de Tela">
        <action name="Execute"><command>lxrandr</command></action>
      </item>
      <item label="Energia e Bateria">
        <action name="Execute"><command>xfce4-power-manager-settings</command></action>
      </item>
      <item label="Controle de Volume">
        <action name="Execute"><command>pavucontrol</command></action>
      </item>
      <item label="Conexões de Rede">
        <action name="Execute"><command>nm-connection-editor</command></action>
      </item>
      <item label="Aparência do Openbox">
        <action name="Execute"><command>obconf</command></action>
      </item>
      <item label="Recarregar Configurações">
        <action name="Reconfigure" />
      </item>
    </menu>
    <separator />
    <item label="Encerrar Sessão">
      <action name="Exit" />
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

    # --- SUB-BLOCO 6.5: Configuração e Tema Escuro do Rofi (clique único + ícones) ---
    cat << 'EOF' > "$HOME_DIR/.config/rofi/config.rasi"
configuration {
    modi: "drun";
    show-icons: true;
    icon-theme: "Papirus-Dark";
    display-drun: "Aplicativos";
    drun-display-format: "{name}";
    disable-history: false;
    sidebar-mode: false;
    font: "DejaVu Sans 10";
    hover-select: true;
    me-select-entry: "";
    me-accept-entry: "MousePrimary";
}

@theme "orchis-dark"
EOF

    cat << 'EOF' > "$HOME_DIR/.config/rofi/orchis-dark.rasi"
* {
    bg:          #1e1e1e;
    bg-alt:      #2b2b2b;
    fg:          #eeeeee;
    accent:      #2b5b84;
    border-col:  #383838;

    background-color: @bg;
    text-color:       @fg;
    margin:           0;
    padding:          0;
    spacing:          0;
}

window {
    location:         southwest;
    anchor:           southwest;
    x-offset:         4px;
    y-offset:         -38px;
    width:            340px;
    border:           1px;
    border-color:     @border-col;
    border-radius:    6px;
    background-color: @bg;
}

mainbox {
    padding: 8px;
    spacing: 8px;
}

inputbar {
    background-color: @bg-alt;
    border-radius:    4px;
    padding:          6px 10px;
    spacing:          8px;
    children:         [ prompt, entry ];
}

prompt {
    background-color: transparent;
    text-color:       #7cb7ff;
    font:             "DejaVu Sans Bold 10";
}

entry {
    background-color: transparent;
    placeholder:      "Pesquisar...";
    placeholder-color:#888888;
}

listview {
    lines:            10;
    columns:          1;
    fixed-height:     true;
    scrollbar:        false;
    spacing:          2px;
}

element {
    padding:          6px 8px;
    spacing:          10px;
    border-radius:    4px;
    background-color: transparent;
}

element selected {
    background-color: @accent;
    text-color:       #ffffff;
}

element-icon {
    size:             22px;
    background-color: transparent;
}

element-text {
    background-color: transparent;
    text-color:       inherit;
    vertical-align:   0.5;
}
EOF

    # --- SUB-BLOCO 6.6: Painel Tint2 (Menu Rofi + Tarefas + Bandeja + Bateria + Relógio + Energia) ---
    cat << 'EOF' > "$HOME_DIR/.config/tint2/tint2rc"
# Backgrounds
rounded = 0
border_width = 0
background_color = #1e1e1e 96
border_color = #383838 100

rounded = 4
border_width = 0
background_color = #2b5b84 100
border_color = #2b5b84 100

rounded = 4
border_width = 0
background_color = #333333 100
border_color = #333333 100

rounded = 4
border_width = 0
background_color = #a33333 100
border_color = #a33333 100

# Panel
panel_items = PTSBCP
panel_size = 100% 34
panel_margin = 0 0
panel_padding = 4 2 4
panel_background_id = 1
wm_menu = 1
panel_dock = 0
panel_position = bottom center horizontal
panel_layer = top
panel_monitor = all
autohide = 0

# Menu button (Rofi)
button = new
button_text = ☰ Menu
button_lclick_command = pkill rofi || rofi -show drun
button_font = DejaVu Sans Bold 10
button_font_color = #ffffff 100
button_padding = 12 4
button_background_id = 2

# Power button (Sair / Reiniciar / Desligar)
button = new
button_text = ⏻
button_lclick_command = pkill rofi || sh -c "$HOME/.local/bin/powermenu.sh"
button_font = DejaVu Sans Bold 11
button_font_color = #ffffff 100
button_padding = 10 4
button_background_id = 4

# Taskbar (icons only)
taskbar_mode = single_desktop
taskbar_hide_if_empty = 0
taskbar_padding = 4 2 4
taskbar_background_id = 0
taskbar_name = 0
task_icon = 1
task_text = 0
task_maximum_size = 36 32
task_padding = 4 2 4
task_background_id = 0
task_active_background_id = 3
mouse_left = toggle_iconify
mouse_middle = close

# System tray
systray_padding = 6 4 6
systray_background_id = 0
systray_icon_size = 18

# Battery (exibida automaticamente apenas se o computador tiver bateria)
battery_tooltip = 1
battery_low_status = 15
battery_low_cmd = xfce4-power-manager-settings
battery_full_cmd =
bat1_font = DejaVu Sans Bold 9
bat2_font = DejaVu Sans 7
battery_font_color = #ffffff 100
bat1_format = %p
bat2_format = %s
battery_padding = 6 2
battery_background_id = 0
battery_hide = 101
battery_lclick_command = xfce4-power-manager-settings

# Clock
time1_format = %H:%M
time2_format = %d/%m/%Y
time1_font = DejaVu Sans Bold 9
time2_font = DejaVu Sans 8
clock_font_color = #ffffff 100
clock_padding = 8 2
clock_background_id = 0
EOF

    # --- SUB-BLOCO 6.7: Remoção de itens duplicados no menu ---
    OCULTAR_APPS="pcmanfm-desktop-pref.desktop nm-connection-editor.desktop"
    for app in $OCULTAR_APPS; do
        if [ -f "/usr/share/applications/$app" ]; then
            cp "/usr/share/applications/$app" "$HOME_DIR/.local/share/applications/$app"
            sed -i '/^NoDisplay=/d;/^Hidden=/d' "$HOME_DIR/.local/share/applications/$app"
            printf "\nNoDisplay=true\nHidden=true\n" >> "$HOME_DIR/.local/share/applications/$app"
        fi
    done

    # --- SUB-BLOCO 6.8: Atualização de caches e permissões ---
    update-desktop-database /usr/share/applications 2>/dev/null || true
    su - "$USUARIO" -c "update-desktop-database ~/.local/share/applications" 2>/dev/null || true
    gtk-update-icon-cache -f /usr/share/icons/Papirus-Dark 2>/dev/null || true
    gtk-update-icon-cache -f /usr/share/icons/Papirus 2>/dev/null || true
    gtk-update-icon-cache -f /usr/share/icons/hicolor 2>/dev/null || true

    chown -R "$USUARIO":"$USUARIO" "$HOME_DIR/.config" "$HOME_DIR/.local" "$HOME_DIR/.gtkrc-2.0" "$HOME_DIR/.profile"
    printf "=== Ambiente Openbox configurado com sucesso para: %s ===\n" "$USUARIO"
fi


# ==============================================================================
# BLOCO 7: LIMPEZA FINAL DE PACOTES E CACHE
# ==============================================================================
printf "=== [7/7] Limpando cache de pacotes ===\n"
apt-get autoremove -y -qq
apt-get clean

printf "\n=================================================================\n"
printf "Instalação Xorg + Openbox + Rofi + Flatpak concluída!\n"
printf "Reinicie o sistema digitando: reboot\n"
printf "=================================================================\n"
