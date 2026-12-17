#!/usr/bin/env bash
set -euo pipefail

main() {
  # Verifica se não está sendo executado como root
  if [ "$EUID" -eq 0 ]; then
    echo "Erro: execute este script como usuário comum (não use root/sudo)." >&2
    exit 1
  fi

  echo "=== 1. Atualizando repositórios e habilitando contrib/non-free ==="
  sudo apt update
  sudo apt install -y curl wget

  # Garante contrib, non-free e non-free-firmware no sources.list (Debian 12/13+)
  sudo sed -i 's/main$/main contrib non-free non-free-firmware/g' /etc/apt/sources.list || true
  sudo apt update && sudo apt upgrade -y

  echo "=== 2. Instalando Xorg, LightDM, i3-wm, Rofi, Polybar e Sakura ==="
  sudo apt install -y --no-install-recommends \
    xorg xinit x11-xserver-utils dbus-x11 \
    lightdm lightdm-gtk-greeter \
    i3-wm i3lock suckless-tools \
    rofi polybar sakura \
    nitrogen picom dunst libnotify-bin \
    lxappearance lxpolkit

  echo "=== 2.1. Configurando LightDM para exibir a lista de usuários ==="
  sudo mkdir -p /etc/lightdm/lightdm.conf.d
  sudo tee /etc/lightdm/lightdm.conf.d/01-show-users.conf > /dev/null <<'EOF'
[Seat:*]
greeter-session=lightdm-gtk-greeter
greeter-hide-users=false
greeter-show-manual-login=false
EOF
  sudo systemctl enable lightdm

  echo "=== 3. Áudio (PipeWire) e Rede (NetworkManager) ==="
  sudo apt install -y \
    pipewire pipewire-audio wireplumber pipewire-pulse \
    pavucontrol pamixer alsa-utils \
    network-manager network-manager-gnome

  sudo systemctl enable NetworkManager

  echo "=== 4. Compactadores (todos os formatos de arquivo) ==="
  sudo apt install -y \
    zip unzip p7zip-full p7zip-rar unrar-free tar bzip2 xz-utils \
    lzma gzip file-roller

  echo "=== 5. Codecs de Áudio e Vídeo ==="
  sudo apt install -y \
    ffmpeg libavcodec-extra \
    gstreamer1.0-plugins-base gstreamer1.0-plugins-good \
    gstreamer1.0-plugins-bad gstreamer1.0-plugins-ugly \
    gstreamer1.0-libav vlc mpv

  echo "=== 6. Impressoras (CUPS + Interface Gráfica) ==="
  sudo apt install -y \
    cups system-config-printer printer-driver-all

  sudo systemctl enable cups
  sudo usermod -aG lpadmin "$USER"

  echo "=== 7. Gerenciamento de Partições e Sistemas de Arquivos ==="
  sudo apt install -y \
    gparted parted gdisk dosfstools ntfs-3g exfatprogs e2fsprogs btrfs-progs

  echo "=== 8. Fontes (Sistema, Ícones e Emojis) ==="
  sudo apt install -y \
    fonts-dejavu fonts-liberation fonts-noto fonts-noto-color-emoji \
    fonts-font-awesome fonts-powerline fonts-hack-ttf
  fc-cache -fv

  echo "=== 9. Utilitários básicos (Gerenciador de arquivos, brilho, bateria e pastas) ==="
  sudo apt install -y \
    thunar thunar-archive-plugin thunar-volman gvfs \
    brightnessctl upower acpi xfce4-power-manager \
    xdg-user-dirs

  xdg-user-dirs-update

  echo "=== 10. Definindo Sakura como terminal padrão ==="
  sudo update-alternatives --set x-terminal-emulator /usr/bin/sakura || true

  echo "=== 11. Criando configurações do i3, Rofi e Polybar ==="
  mkdir -p "$HOME/.config/i3" "$HOME/.config/polybar" "$HOME/.config/rofi"

  # --- Configuração do Rofi (apenas programas instalados - modo drun) ---
  cat <<'EOF' > "$HOME/.config/rofi/config.rasi"
configuration {
  modi: "drun";
  show-icons: true;
  icon-theme: "Adwaita";
  display-drun: "Apps";
  drun-display-format: "{name}";
  font: "Hack 11";
}
@theme "Arc-Dark"
EOF

  # --- Script de inicialização da Polybar ---
  cat <<'EOF' > "$HOME/.config/polybar/launch.sh"
#!/usr/bin/env bash
killall -q polybar
while pgrep -u "$UID" -x polybar >/dev/null; do sleep 1; done
polybar main &
EOF
  chmod +x "$HOME/.config/polybar/launch.sh"

  # --- Configuração estilizada da Polybar ---
  cat <<'EOF' > "$HOME/.config/polybar/config.ini"
[colors]
background = #ee1e1e2e
background-alt = #313244
foreground = #cdd6f4
primary = #89b4fa
secondary = #a6e3a1
alert = #f38ba8
disabled = #6c7086

[bar/main]
width = 100%
height = 26pt
radius = 0
background = ${colors.background}
foreground = ${colors.foreground}
line-size = 2pt
border-size = 0pt
padding-left = 1
padding-right = 2
module-margin = 1
separator = |
separator-foreground = ${colors.disabled}

font-0 = "Hack:size=10;2"
font-1 = "Font Awesome 6 Free Solid:size=10;2"
font-2 = "Noto Color Emoji:scale=10;2"

modules-left = xworkspaces xwindow
modules-right = pulseaudio wlan eth battery date tray

cursor-click = pointer
cursor-scroll = ns-resize
enable-ipc = true

[module/xworkspaces]
type = internal/xworkspaces
label-active = %name%
label-active-background = ${colors.background-alt}
label-active-underline = ${colors.primary}
label-active-padding = 1
label-occupied = %name%
label-occupied-padding = 1
label-urgent = %name%
label-urgent-background = ${colors.alert}
label-urgent-padding = 1
label-empty = %name%
label-empty-foreground = ${colors.disabled}
label-empty-padding = 1

[module/xwindow]
type = internal/xwindow
label = %title:0:45:...%

[module/pulseaudio]
type = internal/pulseaudio
format-volume-prefix = " "
format-volume-prefix-foreground = ${colors.primary}
format-volume = <label-volume>
label-volume = %percentage%%
label-muted = " muted"
label-muted-foreground = ${colors.disabled}
click-right = pavucontrol

[module/wlan]
type = internal/network
interface-type = wireless
interval = 3.0
format-connected = " <label-connected>"
format-connected-foreground = ${colors.secondary}
label-connected = %essid%
format-disconnected = " off"
format-disconnected-foreground = ${colors.disabled}

[module/eth]
type = internal/network
interface-type = wired
interval = 3.0
format-connected = " <label-connected>"
format-connected-foreground = ${colors.secondary}
label-connected = %local_ip%
format-disconnected =

[module/battery]
type = internal/battery
full-at = 99
low-at = 15
battery = BAT0
adapter = AC
poll-interval = 5
format-charging = " <label-charging>"
format-charging-foreground = ${colors.secondary}
format-discharging = " <label-discharging>"
format-discharging-foreground = ${colors.primary}
format-full = " 100%"
format-low = " <label-low>"
format-low-foreground = ${colors.alert}
label-charging = %percentage%%
label-discharging = %percentage%%
label-low = %percentage%%

[module/date]
type = internal/date
interval = 1
date = %d/%m/%Y %H:%M
label = " %date%"
label-foreground = ${colors.foreground}

[module/tray]
type = internal/tray
tray-spacing = 6px
EOF

  # --- Configuração do i3 (atalhos padrão + Sakura + Rofi + Polybar) ---
  cat <<'EOF' > "$HOME/.config/i3/config"
# Tecla Mod (Mod4 = Super/Windows)
set $mod Mod4

# Fonte do i3
font pango:Hack 10

# Inicia aplicativos essenciais com a sessão
exec --no-startup-id dex --autostart --environment i3
exec --no-startup-id lxpolkit
exec --no-startup-id nm-applet
exec --no-startup-id xfce4-power-manager
exec --no-startup-id picom -b
exec --no-startup-id dunst
exec_always --no-startup-id ~/.config/polybar/launch.sh

# Terminal padrão: Sakura
bindsym $mod+Return exec sakura

# Fechar janela em foco
bindsym $mod+Shift+q kill

# Menu de programas: Rofi mostrando somente aplicativos instalados (drun)
bindsym $mod+d exec --no-startup-id rofi -show drun

# Controle de volume (PipeWire / PulseAudio)
bindsym XF86AudioRaiseVolume exec --no-startup-id pamixer -i 5
bindsym XF86AudioLowerVolume exec --no-startup-id pamixer -d 5
bindsym XF86AudioMute exec --no-startup-id pamixer -t

# Controle de brilho
bindsym XF86MonBrightnessUp exec --no-startup-id brightnessctl set +10%
bindsym XF86MonBrightnessDown exec --no-startup-id brightnessctl set 10%-

# Atalhos padrão de foco
bindsym $mod+j focus left
bindsym $mod+k focus down
bindsym $mod+l focus up
bindsym $mod+semicolon focus right
bindsym $mod+Left focus left
bindsym $mod+Down focus down
bindsym $mod+Up focus up
bindsym $mod+Right focus right

# Mover janelas
bindsym $mod+Shift+j move left
bindsym $mod+Shift+k move down
bindsym $mod+Shift+l move up
bindsym $mod+Shift+semicolon move right
bindsym $mod+Shift+Left move left
bindsym $mod+Shift+Down move down
bindsym $mod+Shift+Up move up
bindsym $mod+Shift+Right move right

# Divisão horizontal/vertical e tela cheia
bindsym $mod+h split h
bindsym $mod+v split v
bindsym $mod+f fullscreen toggle

# Layout (empilhado, abas, alternar)
bindsym $mod+s layout stacking
bindsym $mod+w layout tabbed
bindsym $mod+e layout toggle split

# Janela flutuante
bindsym $mod+Shift+space floating toggle
bindsym $mod+space focus mode_toggle

# Workspaces padrão (1-10)
set $ws1 "1"
set $ws2 "2"
set $ws3 "3"
set $ws4 "4"
set $ws5 "5"
set $ws6 "6"
set $ws7 "7"
set $ws8 "8"
set $ws9 "9"
set $ws10 "10"

bindsym $mod+1 workspace number $ws1
bindsym $mod+2 workspace number $ws2
bindsym $mod+3 workspace number $ws3
bindsym $mod+4 workspace number $ws4
bindsym $mod+5 workspace number $ws5
bindsym $mod+6 workspace number $ws6
bindsym $mod+7 workspace number $ws7
bindsym $mod+8 workspace number $ws8
bindsym $mod+9 workspace number $ws9
bindsym $mod+0 workspace number $ws10

bindsym $mod+Shift+1 move container to workspace number $ws1
bindsym $mod+Shift+2 move container to workspace number $ws2
bindsym $mod+Shift+3 move container to workspace number $ws3
bindsym $mod+Shift+4 move container to workspace number $ws4
bindsym $mod+Shift+5 move container to workspace number $ws5
bindsym $mod+Shift+6 move container to workspace number $ws6
bindsym $mod+Shift+7 move container to workspace number $ws7
bindsym $mod+Shift+8 move container to workspace number $ws8
bindsym $mod+Shift+9 move container to workspace number $ws9
bindsym $mod+Shift+0 move container to workspace number $ws10

# Recarregar, reiniciar e sair do i3
bindsym $mod+Shift+c reload
bindsym $mod+Shift+r restart
bindsym $mod+Shift+e exec "i3-nagbar -t warning -m 'Sair do i3?' -B 'Sim, sair' 'i3-msg exit'"

# Modo de redimensionamento
mode "resize" {
        bindsym j resize shrink width 10 px or 10 ppt
        bindsym k resize grow height 10 px or 10 ppt
        bindsym l resize shrink height 10 px or 10 ppt
        bindsym semicolon resize grow width 10 px or 10 ppt
        bindsym Left resize shrink width 10 px or 10 ppt
        bindsym Down resize grow height 10 px or 10 ppt
        bindsym Up resize shrink height 10 px or 10 ppt
        bindsym Right resize grow width 10 px or 10 ppt
        bindsym Return mode "default"
        bindsym Escape mode "default"
        bindsym $mod+r mode "default"
}
bindsym $mod+r mode "resize"

# Estética limpa (bordas e espaçamentos)
default_border pixel 2
gaps inner 6
gaps outer 2
EOF

  # Arquivo .xinitrc caso queira iniciar via startx
  echo "exec i3" > "$HOME/.xinitrc"

  echo "=== Instalação concluída! ==="
  echo "Reinicie o sistema com 'sudo reboot' e selecione a sessão i3 na tela de login."
}

# Só executa quando o script inteiro for carregado (seguro para curl | bash)
main "$@"
