# 1. Atualiza o topo do menu (barra de pesquisa + apenas os 3 favoritos)
cat > ~/.config/jgmenu/prepend.csv <<'EOF'
^filter(Pesquisar...)
Navegador Chromium,chromium,chromium
Terminal,xfce4-terminal,utilities-terminal
Gerenciador de arquivos,thunar,system-file-manager
^sep()
EOF

# 2. Cria lista de bloqueio para ocultar preferencias internas redundantes de aplicativos
cat > ~/.config/jgmenu/blacklist <<'EOF'
xfce4-terminal-settings
thunar-settings
thunar-volman-settings
thunar-bulk-rename
exo-preferred-applications
exo-terminal-emulator
exo-file-manager
exo-web-browser
exo-mail-reader
debian-uxterm
debian-xterm
EOF

# 3. Melhora o visual do jgmenu, ativa filtro sem duplicados e barra de pesquisa
cat > ~/.config/jgmenu/jgmenurc <<'EOF'
stay_alive = 0
tint2_look = 0
csv_cmd = apps
csv_name_format = %n
csv_no_duplicates = 1
csv_single_window = 1
position_mode = fixed
menu_halign = left
menu_valign = bottom
menu_margin_x = 6
menu_margin_y = 40
menu_width = 280
menu_padding_top = 8
menu_padding_right = 8
menu_padding_bottom = 8
menu_padding_left = 8
menu_radius = 8
menu_border = 1
item_margin_x = 2
item_margin_y = 2
item_height = 32
item_radius = 6
item_border = 0
sep_height = 6
sep_halign = center
font = DejaVu Sans 10
icon_size = 22
icon_theme = Papirus-Dark
color_menu_bg = #262b33 98
color_menu_border = #383c4a 100
color_norm_bg = #262b33 0
color_norm_fg = #d3dae3 100
color_sel_bg = #5294e2 100
color_sel_fg = #ffffff 100
color_sel_border = #5294e2 100
color_sep_fg = #383c4a 100
color_scroll_ind = #5294e2 100
color_title_fg = #5294e2 100
color_title_bg = #2f343f 100
color_title_border = #383c4a 100
EOF

# 4. Reinicia qualquer instancia pendente do jgmenu
pkill -x jgmenu 2>/dev/null || true
