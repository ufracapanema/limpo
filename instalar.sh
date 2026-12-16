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
# BLOCO 3: SERVIDOR GRÁFICO (XORG) E TELA DE BOOT (PLYMOUTH + BGRT)
# ==============================================================================
printf "=== [3/7] Instalando Xorg mínimo e Plymouth (tema BGRT) ===\n"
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


# ==============================================================================
# BLOCO 4: GERENCIADOR DE JANELAS, PAINEL, MENU E UTILITÁRIOS GRÁFICOS
# ==============================================================================
printf "=== [4/7] Instalando Openbox, Tint2, jgmenu e LXRandR ===\n"
apt-get install -y --no-install-recommends \
    openbox \
    obconf \
    tint2 \
    jgmenu \
    menu-xdg \
    desktop-file-utils \
    xdg-user-dirs \
    lxrandr


# ==============================================================================
# BLOCO 5: REDE, NAVEGADOR, TEMAS, DEPENDÊNCIAS LINUX TOYS E COMPILAÇÃO DO LY
# ==============================================================================
printf "=== [5/7] Instalando rede, Chromium, temas e compilando o Ly ===\n"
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
    orchis-gtk-theme \
    papirus-icon-theme \
    hicolor-icon-theme \
    adwaita-icon-theme \
    librsvg2-common \
    gtk2-engines-murrine \
    curl \
    sudo \
    zenity \
    gir1.2-gtk-3.0 \
    git \
    ca-certificates \
    build-essential \
    libpam0g-dev \
    libxcb-xkb-dev \
    xz-utils

# Habilita gerenciamento total das interfaces pelo NetworkManager
if [ -f /etc/NetworkManager/NetworkManager.conf ]; then
    sed -i 's/managed=false/managed=true/g' /etc/NetworkManager/NetworkManager.conf
fi

# Baixa o binário oficial do Zig em /tmp (não existe no apt do Debian 13)
rm -rf /tmp/zig /tmp/zig.tar.xz /tmp/ly
curl -fsSL https://ziglang.org/download/0.13.0/zig-linux-x86_64-0.13.0.tar.xz -o /tmp/zig.tar.xz
tar -xf /tmp/zig.tar.xz -C /tmp
mv /tmp/zig-linux-x86_64-0.13.0 /tmp/zig

# Clona, compila e instala o Ly (fairyglade/ly)
git clone --depth 1 https://github.com/fairyglade/ly.git /tmp/ly
cd /tmp/ly
/tmp/zig/zig build
/tmp/zig/zig build installexe -Dinit_system=systemd
cd /

# Remove binário do Zig, código-fonte e pacotes de compilação para manter o sistema leve
rm -rf /tmp/ly /tmp/zig /tmp/zig.tar.xz
apt-get purge -y --auto-remove git build-essential libpam0g-dev libxcb-xkb-dev xz-utils

# Ajusta a configuração do Ly (/etc/ly/config.ini) para salvar último usuário e sessão
if [ -f /etc/ly/config.ini ]; then
    sed -i 's/^#* *save *=.*/save = true/' /etc/ly/config.ini
    sed -i 's/^#* *load *=.*/load = true/' /etc/ly/config.ini
    sed -i 's/^#* *hide_borders *=.*/hide_borders = false/' /etc/ly/config.ini
    sed -i 's/^#* *blank_password *=.*/blank_password = false/' /etc/ly/config.ini
fi

# Desativa o getty padrão no tty2 (onde o Ly atua) e ativa os serviços
systemctl disable getty@tty2.service 2>/dev/null || true
systemctl set-default graphical.target
systemctl enable NetworkManager
systemctl enable ly.service


# ==============================================================================
# BLOCO 6: CONFIGURAÇÃO DO PERFIL DO USUÁRIO (TEMAS, PASTAS, MENU E PAINEL)
# ==============================================================================
printf "=== [6/7] Configurando ambiente gráfico do usuário ===\n"
USUARIO=$(awk -F: '$3 >= 1000 && $3 < 60000 {print $1; exit}' /etc/passwd)

if [ -n "$USUARIO" ]; then
    HOME_DIR=$(eval echo "~$USUARIO")

    # --- SUB-BLOCO 6.1: Criação de diretórios e pastas padrão pt_BR ---
    mkdir -p "$HOME_DIR/.config/openbox"
    mkdir -p "$HOME_DIR/.config/tint2"
    mkdir -p "$HOME_DIR/.config/jgmenu"
    mkdir -p "$HOME_DIR/.config/gtk-3.0"
    mkdir -p "$HOME_DIR/.config/gtk-4.0"
    mkdir -p "$HOME_DIR/.local/share/applications"

    su - "$USUARIO" -c "LANG=pt_BR.UTF-8 xdg-user-dirs-update --force" || true

    # --- SUB-BLOCO 6.2: Temas GTK 2, GTK 3 e GTK 4 (Orchis-Dark + Papirus-Dark) ---
    cat << 'EOF' > "$HOME_DIR/.config/gtk-3.0/settings.ini"
[Settings]
gtk-theme-name=Orchis-Dark
gtk-icon-theme-name=Papirus-Dark
gtk-fallback-icon-theme=Papirus
gtk-font-name=DejaVu Sans 10
gtk-cursor-theme-name=Adwaita
gtk-application-prefer-dark-theme=1
EOF
    cp "$HOME_DIR/.config/gtk-3.0/settings.ini" "$HOME_DIR/.config/gtk-4.0/settings.ini"

    cat << 'EOF' > "$HOME_DIR/.gtkrc-2.0"
gtk-theme-name="Orchis-Dark"
gtk-icon-theme-name="Papirus-Dark"
gtk-fallback-icon-theme="Papirus"
gtk-font-name="DejaVu Sans 10"
EOF

    cat << 'EOF' >> "$HOME_DIR/.profile"

# Tema visual padrão
export GTK_THEME=Orchis-Dark
EOF

    # --- SUB-BLOCO 6.3: Inicialização automática (Autostart) e bordas do Openbox ---
    cat << 'EOF' > "$HOME_DIR/.config/openbox/autostart"
# Inicia o painel Tint2
tint2 &

# Agente de autenticação (montagem de discos e rede)
lxpolkit &

# Ícone do gerenciador de rede na bandeja
nm-applet &
EOF

    if [ -f /etc/xdg/openbox/rc.xml ]; then
        cp /etc/xdg/openbox/rc.xml "$HOME_DIR/.config/openbox/rc.xml"
        sed -i 's|<name>Clearlooks</name>|<name>Onyx</name>|g' "$HOME_DIR/.config/openbox/rc.xml"
    fi

    # --- SUB-BLOCO 6.4: Menu de clique direito do Openbox (pt_BR) ---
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
      <item label="Resolução de Tela">
        <action name="Execute"><command>lxrandr</command></action>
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

    # --- SUB-BLOCO 6.5: Configuração visual e itens do jgmenu ---
    cat << 'EOF' > "$HOME_DIR/.config/jgmenu/jgmenurc"
stay_alive          = 0
tint2_look          = 0
position_mode       = fixed
menu_margin_x       = 0
menu_margin_y       = 34
menu_valign         = bottom
menu_halign         = left
terminal_exec       = lxterminal
terminal_args       = -e
monitor             = 0
item_margin_x       = 4
item_margin_y       = 4
item_height         = 28
item_padding_x      = 8
item_radius         = 4
item_border         = 0
sep_height          = 6
font                = DejaVu Sans 10
icon_size           = 20
icon_theme          = Papirus-Dark
arrow_string        = ▸
color_menu_bg       = #1e1e1e 98
color_menu_border   = #383838 100
color_norm_bg       = #1e1e1e 0
color_norm_fg       = #eeeeee 100
color_sel_bg        = #2b5b84 100
color_sel_fg        = #ffffff 100
color_sep_fg        = #383838 100
csv_cmd             = apps
EOF

    cat << 'EOF' > "$HOME_DIR/.config/jgmenu/prepend.csv"
Terminal,lxterminal,utilities-terminal
Navegador Web,chromium,chromium
Gerenciador de Arquivos,pcmanfm,system-file-manager
^sep()
EOF

    cat << 'EOF' > "$HOME_DIR/.config/jgmenu/append.csv"
^sep()
Resolução de Tela,lxrandr,preferences-desktop-display
Conexões de Rede,nm-connection-editor,preferences-system-network
^sep()
Encerrar Sessão,openbox --exit,system-log-out
Reiniciar,systemctl reboot,system-reboot
Desligar,systemctl poweroff,system-shutdown
EOF

# --- SUB-BLOCO 6.6: Ajuste de categorias e remoção de duplicatas no menu ---
    # Oculta o tint2 (que já inicia sozinho), itens inúteis e duplicados (mantendo o configurador tint2conf)
    OCULTAR_APPS="jgmenu.desktop tint2.desktop pcmanfm-desktop-pref.desktop lxterminal.desktop chromium.desktop lxrandr.desktop nm-connection-editor.desktop"

    for app in $OCULTAR_APPS; do
        if [ -f "/usr/share/applications/$app" ]; then
            cp "/usr/share/applications/$app" "$HOME_DIR/.local/share/applications/$app"
            sed -i '/^NoDisplay=/d;/^Hidden=/d' "$HOME_DIR/.local/share/applications/$app"
            printf "\nNoDisplay=true\nHidden=true\n" >> "$HOME_DIR/.local/share/applications/$app"
        fi
    done

    # Mantém o PCManFM nos favoritos (prepend.csv) e APENAS na categoria Sistema (remove de Acessórios)
    if [ -f "/usr/share/applications/pcmanfm.desktop" ]; then
        cp "/usr/share/applications/pcmanfm.desktop" "$HOME_DIR/.local/share/applications/pcmanfm.desktop"
        sed -i '/^NoDisplay=/d;/^Hidden=/d;/^Categories=/d' "$HOME_DIR/.local/share/applications/pcmanfm.desktop"
        printf "\nCategories=System;FileManager;\n" >> "$HOME_DIR/.local/share/applications/pcmanfm.desktop"
    fi

    # --- SUB-BLOCO 6.7: Painel Tint2 (botão Menu à esquerda + barra só de ícones) ---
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
panel_size = 100% 34
panel_margin = 0 0
panel_padding = 0 0 4
panel_background_id = 1
panel_position = bottom center horizontal
panel_layer = top
panel_monitor = all

# Botão de Menu (alinhado no canto inferior esquerdo com o jgmenu)
button = new
button_text = ☰ Menu
button_tooltip = Abrir menu de aplicativos
button_font = DejaVu Sans Bold 10
button_font_color = #ffffff 100
button_background_id = 3
button_padding = 12 4
button_lclick_command = jgmenu_run

# Taskbar (apenas ícones das janelas abertas)
taskbar_mode = single_desktop
taskbar_padding = 4 2 4
taskbar_background_id = 0
taskbar_active_background_id = 2
task_icon = 1
task_text = 0
task_centered = 1
task_maximum_size = 38 30
task_padding = 6 4 6
task_tooltip = 1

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
clock_padding = 8 2
clock_background_id = 0
EOF

    # --- SUB-BLOCO 6.8: Atualização de caches e permissões do usuário ---
    update-desktop-database /usr/share/applications 2>/dev/null || true
    su - "$USUARIO" -c "update-desktop-database ~/.local/share/applications" 2>/dev/null || true
    gtk-update-icon-cache -f /usr/share/icons/Papirus-Dark 2>/dev/null || true
    gtk-update-icon-cache -f /usr/share/icons/Papirus 2>/dev/null || true
    gtk-update-icon-cache -f /usr/share/icons/hicolor 2>/dev/null || true

    chown -R "$USUARIO":"$USUARIO" "$HOME_DIR/.config" "$HOME_DIR/.local" "$HOME_DIR/.gtkrc-2.0" "$HOME_DIR/.profile"
    printf "=== Perfil configurado com sucesso para: %s ===\n" "$USUARIO"
fi


# ==============================================================================
# BLOCO 7: LIMPEZA FINAL DE PACOTES E CACHE
# ==============================================================================
printf "=== [7/7] Limpando cache de pacotes ===\n"
apt-get autoremove -y -qq
apt-get clean

printf "\n=================================================================\n"
printf "Instalação concluída com sucesso!\n"
printf "Reinicie o sistema digitando: reboot\n"
printf "=================================================================\n"
