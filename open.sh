#!/usr/bin/env bash
# Debian 13 (Trixie) minimo: Openbox + tint2 + jgmenu
# pt-BR, Orchis escuro, Papirus escuro, Intel HD 2000/3000 (2a geracao)
#
# Uso (como root):  bash instalar-openbox.sh SEU_USUARIO
# So o Plymouth:    bash instalar-openbox.sh --plymouth
set -euo pipefail
trap 'echo -e "\n[ERRO] Falhou na linha $LINENO. Copie as mensagens acima para analisar." >&2' ERR

msg()   { echo -e "\n\033[1;34m==> $*\033[0m"; }
aviso() { echo -e "\033[1;33m[AVISO] $*\033[0m"; }
erro()  { echo -e "\033[1;31m[ERRO] $*\033[0m" >&2; exit 1; }

[[ $EUID -eq 0 ]] || erro "Rode como root:  su -   e depois   bash instalar-openbox.sh SEU_USUARIO"

configurar_plymouth() {
  msg "Tela de inicializacao (Plymouth, tema bgrt)"
  apt-get install -y --no-install-recommends plymouth plymouth-themes initramfs-tools

  # driver Intel carregado cedo, para a animacao aparecer desde o comeco
  grep -qx i915 /etc/initramfs-tools/modules 2>/dev/null || echo i915 >> /etc/initramfs-tools/modules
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
    update-grub
  else
    aviso "GRUB nao encontrado. Adicione 'quiet splash' ao seu bootloader manualmente."
  fi

  local tema=bgrt
  if [[ ! -f /usr/share/plymouth/themes/bgrt/bgrt.plymouth ]]; then
    tema=spinner
    aviso "Tema bgrt nao encontrado, usando o spinner."
  fi
  plymouth-set-default-theme "$tema"
  update-initramfs -u -k all
}

if [[ "${1:-}" == --plymouth ]]; then
  . /etc/os-release
  [[ "${ID:-}" == debian && "${VERSION_ID:-}" == 13 ]] || erro "Este script foi feito para o Debian 13."
  export DEBIAN_FRONTEND=noninteractive
  apt-get update
  configurar_plymouth
  msg "Pronto! Reinicie o computador com:  systemctl reboot"
  exit 0
fi

USUARIO="${1:-${SUDO_USER:-}}"
[[ -n "$USUARIO" && "$USUARIO" != root ]] || erro "Informe o usuario:  bash instalar-openbox.sh SEU_USUARIO"
id "$USUARIO" &>/dev/null || erro "O usuario '$USUARIO' nao existe."
CASA="$(getent passwd "$USUARIO" | cut -d: -f6)"
GRUPO="$(id -gn "$USUARIO")"
. /etc/os-release
[[ "${ID:-}" == debian && "${VERSION_ID:-}" == 13 ]] || erro "Este script foi feito para o Debian 13."

DATA="$(date +%Y%m%d-%H%M%S)"
export DEBIAN_FRONTEND=noninteractive
instalar() { apt-get install -y --no-install-recommends "$@"; }

msg "Atualizando a lista de pacotes"
apt-get update

msg "Base grafica e video Intel"
instalar xserver-xorg-core xserver-xorg-input-libinput xinit x11-xserver-utils x11-utils \
  libgl1-mesa-dri i965-va-driver dbus-user-session dbus-x11 polkitd lxpolkit \
  ca-certificates xdg-utils xdg-user-dirs fonts-dejavu-core fonts-liberation \
  fonts-noto-color-emoji pciutils

msg "Openbox, barra, menu e papel de parede"
instalar openbox obconf tint2 jgmenu nitrogen arandr

msg "Tela de login"
instalar lightdm lightdm-gtk-greeter

msg "Rede"
instalar network-manager network-manager-applet nm-connection-editor wpasupplicant wireless-regdb

msg "Audio"
instalar pipewire-audio pipewire-pulse pipewire-alsa wireplumber rtkit pavucontrol pasystray

msg "Impressoras"
apt-get install -y cups cups-client cups-filters system-config-printer cups-pk-helper \
  printer-driver-all avahi-daemon ipp-usb

msg "Energia e gerenciador de tarefas"
instalar xfce4-power-manager upower lxtask

msg "Terminal, arquivos e Chromium"
instalar xfce4-terminal thunar thunar-volman thunar-archive-plugin xarchiver unzip \
  gvfs gvfs-backends gvfs-fuse udisks2 tumbler chromium chromium-l10n chromium-sandbox

msg "Temas e icones"
instalar orchis-gtk-theme papirus-icon-theme adwaita-icon-theme librsvg2-common \
  gtk2-engines-murrine gnome-themes-extra dconf-cli dconf-gsettings-backend \
  gsettings-desktop-schemas

msg "Firmwares e microcodigo (se o non-free-firmware estiver ativo)"
for p in intel-microcode firmware-linux-free firmware-misc-nonfree firmware-iwlwifi \
         firmware-realtek firmware-atheros firmware-brcm80211; do
  instalar "$p" || aviso "Nao instalei $p (verifique se o repositorio non-free-firmware esta ativo)."
done

msg "Idioma pt-BR e teclado ABNT2"
instalar locales console-setup keyboard-configuration
sed -i 's/^# *pt_BR.UTF-8 UTF-8/pt_BR.UTF-8 UTF-8/' /etc/locale.gen
grep -q '^pt_BR.UTF-8 UTF-8' /etc/locale.gen || echo 'pt_BR.UTF-8 UTF-8' >> /etc/locale.gen
locale-gen
update-locale LANG=pt_BR.UTF-8 LANGUAGE=pt_BR:pt:en
cat > /etc/default/keyboard <<'EOF'
XKBMODEL="abnt2"
XKBLAYOUT="br"
XKBVARIANT=""
XKBOPTIONS=""
BACKSPACE="guess"
EOF

msg "Definindo o tema escuro em todo o sistema"
TEMA=""
for t in Orchis-Dark Orchis-Dark-Compact; do
  [[ -d "/usr/share/themes/$t/gtk-3.0" ]] && { TEMA="$t"; break; }
done
if [[ -z "$TEMA" ]]; then
  for d in /usr/share/themes/Orchis*Dark*; do
    [[ -d "$d/gtk-3.0" ]] && { TEMA="$(basename "$d")"; break; }
  done
fi
[[ -n "$TEMA" ]] || { TEMA=Adwaita-dark; aviso "Orchis escuro nao encontrado, usando Adwaita-dark."; }
ICONES=Papirus-Dark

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

mkdir -p /etc/lightdm/lightdm-gtk-greeter.conf.d
cat > /etc/lightdm/lightdm-gtk-greeter.conf.d/50-tema.conf <<EOF
[greeter]
theme-name=$TEMA
icon-theme-name=$ICONES
background=#1e1e1e
EOF

# Tema escuro das bordas das janelas
mkdir -p /usr/share/themes/Openbox-Escuro/openbox-3
cat > /usr/share/themes/Openbox-Escuro/openbox-3/themerc <<'EOF'
border.width: 1
padding.width: 6
padding.height: 4
window.handle.width: 0
window.active.border.color: #3c3c3c
window.inactive.border.color: #2c2c2c
window.active.title.bg: flat solid
window.active.title.bg.color: #212121
window.inactive.title.bg: flat solid
window.inactive.title.bg.color: #2c2c2c
window.active.label.bg: parentrelative
window.inactive.label.bg: parentrelative
window.active.label.text.color: #eeeeee
window.inactive.label.text.color: #888888
window.label.text.justify: center
window.active.button.*.bg: parentrelative
window.inactive.button.*.bg: parentrelative
window.active.button.*.image.color: #dddddd
window.inactive.button.*.image.color: #777777
menu.border.width: 1
menu.border.color: #3c3c3c
menu.title.bg: flat solid
menu.title.bg.color: #212121
menu.title.text.color: #3281ea
menu.items.bg: flat solid
menu.items.bg.color: #2c2c2c
menu.items.text.color: #eeeeee
menu.items.disabled.text.color: #777777
menu.items.active.bg: flat solid
menu.items.active.bg.color: #3281ea
menu.items.active.text.color: #ffffff
menu.separator.color: #444444
osd.border.width: 1
osd.border.color: #3c3c3c
osd.bg: flat solid
osd.bg.color: #2c2c2c
osd.label.bg: parentrelative
osd.label.text.color: #eeeeee
EOF

msg "Criando atalhos do menu"
cat > /usr/local/bin/menu-sistema <<'EOF'
#!/bin/sh
exec jgmenu --csv-file="$HOME/.config/jgmenu/menu.csv"
EOF
chmod 755 /usr/local/bin/menu-sistema

msg "Configurando o usuario $USUARIO"
TMP="$(mktemp -d)"
mkdir -p "$TMP/.config"/{openbox,tint2,jgmenu,gtk-3.0,gtk-4.0}
echo "$GTK_INI" > "$TMP/.config/gtk-3.0/settings.ini"
echo "$GTK_INI" > "$TMP/.config/gtk-4.0/settings.ini"
echo "$GTK2_RC" > "$TMP/.gtkrc-2.0"

cp /etc/xdg/openbox/rc.xml "$TMP/.config/openbox/rc.xml"
sed -i '/<theme>/,/<\/theme>/ s|<name>[^<]*</name>|<name>Openbox-Escuro</name>|' "$TMP/.config/openbox/rc.xml"
sed -i '/<\/keyboard>/i\
  <keybind key="W-t"><action name="Execute"><command>xfce4-terminal</command></action></keybind>\
  <keybind key="W-e"><action name="Execute"><command>thunar</command></action></keybind>\
  <keybind key="W-space"><action name="Execute"><command>menu-sistema</command></action></keybind>\
  <keybind key="C-S-Escape"><action name="Execute"><command>lxtask</command></action></keybind>' "$TMP/.config/openbox/rc.xml"

cat > "$TMP/.config/openbox/menu.xml" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<openbox_menu xmlns="http://openbox.org/3.4/menu">
  <menu id="config-menu" label="Configurações">
    <item label="Rede"><action name="Execute"><command>nm-connection-editor</command></action></item>
    <item label="Áudio"><action name="Execute"><command>pavucontrol</command></action></item>
    <item label="Resolução de vídeo"><action name="Execute"><command>arandr</command></action></item>
    <item label="Impressoras"><action name="Execute"><command>system-config-printer</command></action></item>
    <item label="Papel de parede"><action name="Execute"><command>nitrogen</command></action></item>
    <item label="Energia"><action name="Execute"><command>xfce4-power-manager-settings</command></action></item>
    <item label="Aparência das janelas"><action name="Execute"><command>obconf</command></action></item>
  </menu>
  <menu id="sair-menu" label="Sair">
    <item label="Encerrar sessão"><action name="Exit"><prompt>no</prompt></action></item>
    <item label="Suspender"><action name="Execute"><command>systemctl suspend</command></action></item>
    <item label="Reiniciar"><action name="Execute"><command>systemctl reboot</command></action></item>
    <item label="Desligar"><action name="Execute"><command>systemctl poweroff</command></action></item>
  </menu>
  <menu id="root-menu" label="Menu">
    <item label="Terminal"><action name="Execute"><command>xfce4-terminal</command></action></item>
    <item label="Gerenciador de arquivos"><action name="Execute"><command>thunar</command></action></item>
    <item label="Navegador Chromium"><action name="Execute"><command>chromium</command></action></item>
    <item label="Gerenciador de tarefas"><action name="Execute"><command>lxtask</command></action></item>
    <separator/>
    <menu id="config-menu"/>
    <separator/>
    <item label="Recarregar o Openbox"><action name="Reconfigure"/></item>
    <menu id="sair-menu"/>
  </menu>
</openbox_menu>
EOF

cat > "$TMP/.config/openbox/autostart" <<'EOF'
[ -x "$HOME/.screenlayout/padrao.sh" ] && "$HOME/.screenlayout/padrao.sh"
xsetroot -solid "#1e1e1e"
nitrogen --restore &
tint2 &
lxpolkit &
(sleep 2; nm-applet) &
(sleep 2; pasystray) &
(sleep 2; xfce4-power-manager) &
EOF

cat > "$TMP/.config/jgmenu/menu.csv" <<'EOF'
Terminal,xfce4-terminal,utilities-terminal
Gerenciador de arquivos,thunar,system-file-manager
Navegador Chromium,chromium,chromium
Gerenciador de tarefas,lxtask,utilities-system-monitor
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
tint2_look = 0
position_mode = fixed
menu_halign = left
menu_valign = bottom
menu_margin_x = 4
menu_margin_y = 38
menu_width = 250
menu_radius = 8
item_height = 30
font = DejaVu Sans 10
icon_size = 22
icon_theme = $ICONES
color_menu_bg = #212121 100
color_menu_border = #3c3c3c 100
color_norm_bg = #212121 0
color_norm_fg = #eeeeee 100
color_sel_bg = #3281ea 100
color_sel_fg = #ffffff 100
color_sep_fg = #444444 100
EOF

cat > "$TMP/.config/tint2/tint2rc" <<'EOF'
# fundo 1: painel
rounded = 0
border_width = 0
background_color = #1e1e1e 95
border_color = #000000 0
# fundo 2: janela ativa e botao do menu
rounded = 6
border_width = 0
background_color = #3281ea 70
border_color = #000000 0

panel_items = PTSC
panel_size = 100% 34
panel_position = bottom center horizontal
panel_background_id = 1
panel_padding = 4 2 6
panel_layer = top
strut_policy = follow_size
wm_menu = 1

button = new
button_text = Menu
button_lclick_command = menu-sistema
button_background_id = 2
button_font = DejaVu Sans Bold 10
button_font_color = #ffffff 100
button_padding = 12 4

taskbar_mode = single_desktop
taskbar_padding = 2 0 3
task_text = 1
task_icon = 1
task_maximum_size = 200 30
task_padding = 6 3
task_font = DejaVu Sans 9
task_font_color = #eeeeee 100
task_active_background_id = 2
mouse_left = toggle_iconify

systray_padding = 4 2 6
systray_icon_size = 22
systray_icon_theme = Papirus-Dark

time1_format = %H:%M
time2_format = %d/%m/%Y
time1_font = DejaVu Sans Bold 9
time2_font = DejaVu Sans 7
clock_font_color = #eeeeee 100
clock_padding = 6 0
EOF

# copia para o usuario, guardando backup do que ja existir
while IFS= read -r -d '' f; do
  rel="${f#"$TMP"/}"
  dest="$CASA/$rel"
  [[ -e "$dest" ]] && cp -a "$dest" "$dest.bak-$DATA"
  runuser -u "$USUARIO" -- mkdir -p "$(dirname "$dest")"
  install -o "$USUARIO" -g "$GRUPO" -m 644 "$f" "$dest"
done < <(find "$TMP" -type f -print0)
rm -rf "$TMP"
runuser -u "$USUARIO" -- env LANG=pt_BR.UTF-8 xdg-user-dirs-update || true

for g in audio video netdev lpadmin plugdev; do
  getent group "$g" >/dev/null && usermod -aG "$g" "$USUARIO"
done

configurar_plymouth

msg "Ativando os servicos"
systemctl enable NetworkManager lightdm cups avahi-daemon
systemctl set-default graphical.target
echo /usr/sbin/lightdm > /etc/X11/default-display-manager

# O instalador do Debian deixa a rede no ifupdown, e ai o NetworkManager nao a controla
IFACES=/etc/network/interfaces
if [[ -f $IFACES ]]; then
  if grep -Eqs '^\s*iface\s+\S+\s+inet6?\s+static' "$IFACES" "$IFACES".d/* 2>/dev/null; then
    aviso "Voce usa IP fixo. Nao alterei $IFACES, configure a rede no NetworkManager manualmente."
  else
    cp -a "$IFACES" "$IFACES.bak-$DATA"
    printf 'auto lo\niface lo inet loopback\n' > "$IFACES"
    aviso "Rede passada para o NetworkManager (backup em $IFACES.bak-$DATA)."
    aviso "Se usa Wi-Fi, conecte de novo pelo icone de rede depois de reiniciar."
  fi
fi

apt-get clean
msg "Pronto! Reinicie o computador com:  systemctl reboot"
