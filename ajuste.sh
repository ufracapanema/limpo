bash -c '
set -e

echo "===> 1/5 Trocando vim por mousepad e removendo xterm..."
sudo apt-get purge -y vim vim-runtime xterm 2>/dev/null || true
sudo apt-get install -y --no-install-recommends mousepad xserver-xorg-input-libinput
sudo apt-get autoremove -y

echo "===> 2/5 Ativando toque no touchpad (notebook)..."
if compgen -G "/sys/class/power_supply/BAT*" >/dev/null; then
  sudo mkdir -p /etc/X11/xorg.conf.d
  sudo tee /etc/X11/xorg.conf.d/30-touchpad.conf >/dev/null <<EOF
Section "InputClass"
    Identifier "touchpad"
    Driver "libinput"
    MatchIsTouchpad "on"
    Option "Tapping" "on"
    Option "TappingButtonMap" "lrm"
    Option "NaturalScrolling" "false"
EndSection
EOF
fi

echo "===> 3/5 Reescrevendo tint2rc SEM a palavra Menu..."
mkdir -p "$HOME/.config/tint2"
cat >"$HOME/.config/tint2/tint2rc" <<EOF
rounded = 0
border_width = 0
background_color = #2f343f 100
border_color = #404552 100

rounded = 2
border_width = 0
background_color = #383c4a 100
border_color = #383c4a 100

rounded = 2
border_width = 0
background_color = #5294e2 100
border_color = #5294e2 100

panel_items = PTSC
panel_size = 100% 34
panel_margin = 0 0
panel_padding = 4 2 4
panel_background_id = 1
wm_menu = 0
panel_position = bottom center horizontal
panel_layer = top
autohide = 0

button = new
button_icon = start-here
button_lclick_command = jgmenu_run
button_padding = 6 0
button_background_id = 0

taskbar_mode = single_desktop
taskbar_padding = 4 0 4
task_icon = 1
task_text = 1
task_maximum_size = 190 34
task_padding = 6 2 6
task_font = Sans 9
task_font_color = #d3dae3 100
task_active_font_color = #ffffff 100
task_background_id = 2
task_active_background_id = 3

systray_padding = 6 4 6
systray_background_id = 0
systray_sort = ascending
systray_icon_size = 18

time1_format = %H:%M
time2_format = %d/%m/%Y
time1_font = Sans Bold 9
time2_font = Sans 7
clock_font_color = #d3dae3 100
clock_padding = 8 0
clock_background_id = 0
clock_lclick_command = gsimplecal
EOF

echo "===> 4/5 Fixando jgmenu no canto esquerdo inferior..."
mkdir -p "$HOME/.config/jgmenu"
cat >"$HOME/.config/jgmenu/jgmenurc" <<EOF
tint2_look = 0
csv_cmd = python3 $HOME/.local/bin/jgmenu-limpo.py
position_mode = fixed
at_pointer = 0
menu_halign = left
menu_valign = bottom
menu_margin_x = 0
menu_margin_y = 34
stay_alive = 0
icon_theme = Papirus-Dark
color_menu_bg = #2f343f 100
color_menu_border = #404552 100
color_norm_fg = #d3dae3 100
color_sel_bg = #5294e2 100
color_sel_fg = #ffffff 100
color_sep_fg = #404552 100
EOF

echo "===> 5/5 Reiniciando barra e ícones da bandeja..."
pkill -9 jgmenu 2>/dev/null || true
pkill -9 tint2 2>/dev/null || true
sleep 0.5
nohup tint2 >/dev/null 2>&1 &
sleep 1
pkill nm-applet volumeicon cbatticon blueman-applet 2>/dev/null || true
nohup nm-applet >/dev/null 2>&1 &
nohup volumeicon >/dev/null 2>&1 &
command -v blueman-applet >/dev/null 2>&1 && nohup blueman-applet >/dev/null 2>&1 &
command -v cbatticon >/dev/null 2>&1 && nohup cbatticon >/dev/null 2>&1 &

echo "[✓] CONCLUÍDO!"
'
