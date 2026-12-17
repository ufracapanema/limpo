#!/usr/bin/env bash
set -euo pipefail

echo "===> 1/4 Removendo vim e instalando mousepad..."
sudo apt-get purge -y vim vim-runtime 2>/dev/null || true
sudo apt-get install -y --no-install-recommends mousepad
sudo apt-get autoremove -y

echo "===> 2/4 Removendo a palavra 'Menu' e forçando abertura no canto esquerdo no Tint2..."
sed -i '/^button_text/d' "$HOME/.config/tint2/tint2rc"
sed -i 's|^button_lclick_command = .*|button_lclick_command = jgmenu_run|' "$HOME/.config/tint2/tint2rc"

echo "===> 3/4 Configurando jgmenu para abrir SEMPRE fixo no canto esquerdo inferior..."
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

echo "===> 4/4 Reiniciando jgmenu, Tint2 e ícones da bandeja..."
pkill -9 jgmenu 2>/dev/null || true
pkill tint2 2>/dev/null || true
sleep 0.5
nohup tint2 >/dev/null 2>&1 &
sleep 1

pkill nm-applet volumeicon cbatticon blueman-applet 2>/dev/null || true
nohup nm-applet >/dev/null 2>&1 &
nohup volumeicon >/dev/null 2>&1 &
command -v blueman-applet >/dev/null 2>&1 && nohup blueman-applet >/dev/null 2>&1 &
command -v cbatticon >/dev/null 2>&1 && nohup cbatticon >/dev/null 2>&1 &

echo "[✓] Tudo aplicado!"
