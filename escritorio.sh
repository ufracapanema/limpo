#!/usr/bin/env bash
set -euo pipefail

# ==============================================================================
# Debian 13 (Trixie) - Desktop Mínimo de Escritório (Openbox + Tint2 + LXDE)
# Execução segura via internet, função main() e barra de progresso animada.
# ==============================================================================

LOG_FILE="/var/log/debian13-minimo-desktop.log"
TOTAL_STEPS=9
CURRENT_STEP=0

# Cores simples para interface
C_RESET="\e[0m"
C_BOLD="\e[1m"
C_BLUE="\e[34m"
C_GREEN="\e[32m"
C_RED="\e[31m"
C_DIM="\e[2m"

# ------------------------------------------------------------------------------
# Barra de progresso animada por etapa (0% -> 100% + check ✓)
# ------------------------------------------------------------------------------
draw_bar() {
  local pct="$1"
  local label="$2"
  local spin="${3:-}"
  local width=32
  local filled=$(( pct * width / 100 ))
  local empty=$(( width - filled ))

  local bar_fill bar_empty
  bar_fill=$(printf "%${filled}s" "" | tr ' ' '#')
  bar_empty=$(printf "%${empty}s" "" | tr ' ' '-')

  printf "\r\e[2K${C_BLUE}[${bar_fill}${bar_empty}]${C_RESET} ${C_BOLD}%3d%%${C_RESET} %s %s" "$pct" "$spin" "$label"
}

run_step() {
  local label="$1"
  shift
  CURRENT_STEP=$(( CURRENT_STEP + 1 ))

  local step_tag="[${CURRENT_STEP}/${TOTAL_STEPS}] ${label}"
  local spin_chars='|/-\'
  local i=0
  local pct=0

  # Registra no log e executa a etapa em segundo plano
  {
    echo ""
    echo "=== ${step_tag} ==="
  } >>"$LOG_FILE"

  ( "$@" ) >>"$LOG_FILE" 2>&1 &
  local pid=$!

  # Enquanto o comando estiver rodando, anima de 0% até 95%
  while kill -0 "$pid" 2>/dev/null; do
    local s="${spin_chars:i%4:1}"
    draw_bar "$pct" "$step_tag" "$s"
    sleep 0.25
    i=$(( i + 1 ))

    # Avança mais rápido no começo e desacelera perto de 95% até terminar
    if (( pct < 70 )); then
      pct=$(( pct + 2 ))
    elif (( pct < 95 && i % 4 == 0 )); then
      pct=$(( pct + 1 ))
    fi
  done

  # Confere se terminou sem erro
  local status=0
  wait "$pid" || status=$?

  if [[ $status -eq 0 ]]; then
    local full_bar
    full_bar=$(printf "%32s" "" | tr ' ' '#')
    printf "\r\e[2K${C_GREEN}[${full_bar}]${C_RESET} ${C_BOLD}100%%${C_RESET} ${C_GREEN}✓${C_RESET} %s\n" "$step_tag"
  else
    printf "\r\e[2K${C_RED}[✗] FALHOU${C_RESET} %s (código %d)\n" "$step_tag" "$status"
    echo -e "${C_DIM}Verifique os detalhes no log: ${LOG_FILE}${C_RESET}"
    exit "$status"
  fi
}

# ------------------------------------------------------------------------------
# Verificações iniciais e usuário alvo
# ------------------------------------------------------------------------------
detect_target_user() {
  if [[ -n "${SUDO_USER:-}" && "$SUDO_USER" != "root" ]]; then
    TARGET_USER="$SUDO_USER"
  else
    TARGET_USER="$(awk -F: '$3 >= 1000 && $3 < 65534 { print $1; exit }' /etc/passwd || true)"
  fi

  if [[ -z "${TARGET_USER:-}" ]]; then
    echo -e "${C_RED}Nenhum usuário comum encontrado. Crie um usuário antes de rodar o script.${C_RESET}"
    exit 1
  fi

  TARGET_HOME="$(getent passwd "$TARGET_USER" | cut -d: -f6)"
}

check_requirements() {
  if [[ $EUID -ne 0 ]]; then
    echo -e "${C_RED}Execute como root: sudo bash $0${C_RESET}"
    exit 1
  fi

  if [[ ! -f /etc/os-release ]] || ! grep -q "debian" /etc/os-release; then
    echo -e "${C_RED}Este script foi feito exclusivamente para Debian.${C_RESET}"
    exit 1
  fi

  : >"$LOG_FILE"
  detect_target_user
}

# ------------------------------------------------------------------------------
# Etapas de instalação
# ------------------------------------------------------------------------------
step_update_system() {
  export DEBIAN_FRONTEND=noninteractive
  apt-get update -y
  apt-get full-upgrade -y
}

step_install_base_desktop() {
  export DEBIAN_FRONTEND=noninteractive
  apt-get install -y --no-install-recommends \
    xorg xinit \
    openbox obconf \
    tint2 jgmenu gsimplecal \
    lightdm lightdm-gtk-greeter \
    plymouth plymouth-themes \
    feh azote desktop-base x11-xserver-utils \
    python3 \
    papirus-icon-theme arc-theme lxappearance
}

step_install_office_and_apps() {
  export DEBIAN_FRONTEND=noninteractive
  apt-get install -y --no-install-recommends \
    firefox-esr \
    pcmanfm gvfs gvfs-backends \
    ntfs-3g exfatprogs dosfstools btrfs-progs f2fs-tools udisks2 \
    xarchiver zip unzip p7zip-full unrar-free \
    gdebi \
    evince gpicview xfce4-screenshooter \
    galculator lxterminal lxtask lxrandr \
    hardinfo2 \
    cups system-config-printer printer-driver-all \
    fonts-crosextra-carlito fonts-crosextra-caladea fonts-liberation fonts-dejavu \
    network-manager network-manager-gnome \
    pipewire-audio pavucontrol volumeicon-alsa \
    ffmpeg libavcodec-extra \
    gstreamer1.0-libav gstreamer1.0-plugins-good gstreamer1.0-plugins-bad gstreamer1.0-plugins-ugly
}

step_install_hardware_conditional() {
  export DEBIAN_FRONTEND=noninteractive

  # Bluetooth (só se detectar adaptador)
  if [[ -d /sys/class/bluetooth ]] && [[ -n "$(ls -A /sys/class/bluetooth 2>/dev/null)" ]]; then
    echo "Bluetooth detectado: instalando bluez e blueman..."
    apt-get install -y --no-install-recommends bluez blueman
  else
    echo "Bluetooth não detectado: pulando."
  fi

  # Bateria / Notebook (só se detectar bateria)
  if compgen -G "/sys/class/power_supply/BAT*" >/dev/null; then
    echo "Bateria detectada (notebook): instalando cbatticon..."
    apt-get install -y --no-install-recommends cbatticon
  else
    echo "Desktop sem bateria detectado: pulando cbatticon."
  fi

  # Drivers de vídeo (análise via lspci)
  if command -v lspci >/dev/null 2>&1; then
    local vga_info
    vga_info="$(lspci | grep -iE 'vga|3d|display' || true)"
    echo "Placa(s) de vídeo encontrada(s): $vga_info"

    if echo "$vga_info" | grep -iqE "intel|amd|ati|radeon"; then
      apt-get install -y --no-install-recommends mesa-vulkan-drivers
    fi
    if echo "$vga_info" | grep -iqE "amd|ati|radeon"; then
      apt-get install -y --no-install-recommends firmware-amd-graphics || true
    fi
    if echo "$vga_info" | grep -iq "nvidia"; then
      echo "GPU NVIDIA detectada: instalando driver livre/base (nvidia-detect disponível para proprietário se desejar)."
      apt-get install -y --no-install-recommends nvidia-detect || true
    fi
  fi
}

step_install_flatpak_onlyoffice() {
  export DEBIAN_FRONTEND=noninteractive
  apt-get install -y --no-install-recommends flatpak
  flatpak remote-add --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo
  flatpak install -y --noninteractive flathub org.onlyoffice.desktopeditors
}

step_configure_lightdm_and_plymouth() {
  # LightDM: mostrar lista de usuários + tema escuro
  mkdir -p /etc/lightdm/lightdm.conf.d
  cat >/etc/lightdm/lightdm.conf.d/50-show-users.conf <<'EOF'
[Seat:*]
greeter-hide-users=false
greeter-show-manual-login=false
EOF

  cat >/etc/lightdm/lightdm-gtk-greeter.conf <<'EOF'
[greeter]
theme-name = Arc-Dark
icon-theme-name = Papirus-Dark
background = #2f343f
clock-format = %d/%m/%Y  %H:%M
indicators = ~host;~spacer;~clock;~spacer;~session;~a11y;~power
EOF

  # Plymouth: tema spinfinity + quiet splash no GRUB
  plymouth-set-default-theme -R spinfinity || true

  if [[ -f /etc/default/grub ]]; then
    if ! grep -q "splash" /etc/default/grub; then
      sed -i 's/^GRUB_CMDLINE_LINUX_DEFAULT="\([^"]*\)"/GRUB_CMDLINE_LINUX_DEFAULT="\1 quiet splash"/' /etc/default/grub
    fi
    update-grub || true
  fi

  systemctl enable lightdm NetworkManager cups
}

step_configure_jgmenu() {
  local bin_dir="${TARGET_HOME}/.local/bin"
  local jg_dir="${TARGET_HOME}/.config/jgmenu"
  mkdir -p "$bin_dir" "$jg_dir"

  # Gerador Python: Favoritos no topo + categorias sem duplicatas + sem configs + submenu Configurações + Energia
  cat >"${bin_dir}/jgmenu-limpo.py" <<'PYEOF'
#!/usr/bin/env python3
import os
import re
import configparser
from pathlib import Path

SEARCH_DIRS = [
    Path("/usr/share/applications"),
    Path("/var/lib/flatpak/exports/share/applications"),
    Path.home() / ".local/share/applications",
    Path.home() / ".local/share/flatpak/exports/share/applications",
]

# Ordem de prioridade: um app entra apenas na PRIMEIRA categoria correspondente
CATEGORY_PRIORITY = [
    ("Office", "Escritório", "applications-office"),
    ("Network", "Internet", "applications-internet"),
    ("Graphics", "Gráficos", "applications-graphics"),
    ("AudioVideo", "Multimídia", "applications-multimedia"),
    ("Utility", "Utilitários", "applications-utilities"),
    ("System", "Sistema", "applications-system"),
]

# Categorias de configuração ignoradas no menu principal
IGNORED_CATEGORIES = {
    "Settings", "DesktopSettings", "HardwareSettings",
    "PackageManager", "X-GNOME-Settings-Panel", "X-LXDE-Settings"
}

# Oculta do menu principal porque já estão em Favoritos ou no submenu Configurações
HIDDEN_NAMES = {
    "azote", "lxrandr", "lxappearance", "pavucontrol",
    "system-config-printer", "obconf", "openbox",
    "firefox", "firefox esr", "lxterminal", "pcmanfm"
}

def parse_desktop(path: Path):
    cp = configparser.ConfigParser(interpolation=None)
    try:
        cp.read(path, encoding="utf-8")
    except Exception:
        return None
    if "Desktop Entry" not in cp:
        return None
    entry = cp["Desktop Entry"]
    if entry.get("Type") != "Application":
        return None
    if entry.get("NoDisplay", "").lower() == "true":
        return None
    if entry.get("Hidden", "").lower() == "true":
        return None

    name = entry.get("Name[pt_BR]") or entry.get("Name") or ""
    exec_cmd = entry.get("Exec") or ""
    icon = entry.get("Icon") or "application-x-executable"
    cats_raw = entry.get("Categories") or ""
    if not name or not exec_cmd:
        return None

    # Limpa placeholders (%U, %f, etc.)
    exec_cmd = re.sub(r"\s+%[fFuUdDnNickvm]", "", exec_cmd).strip()
    cats = {c.strip() for c in cats_raw.split(";") if c.strip()}
    return name, exec_cmd, icon, cats

def main():
    buckets = {key: [] for key, _, _ in CATEGORY_PRIORITY}
    seen_names = set()

    for d in SEARCH_DIRS:
        if not d.exists():
            continue
        for desktop_file in sorted(d.glob("*.desktop")):
            parsed = parse_desktop(desktop_file)
            if not parsed:
                continue
            name, exec_cmd, icon, cats = parsed
            name_low = name.lower()

            if name_low in seen_names or any(h in name_low for h in HIDDEN_NAMES):
                continue

            # Ignora apps que sejam só de configuração
            if cats and cats.issubset(IGNORED_CATEGORIES):
                continue
            if "Settings" in cats and not (cats & {"Office", "Network", "Graphics", "AudioVideo"}):
                continue

            for key, _, _ in CATEGORY_PRIORITY:
                if key in cats:
                    buckets[key].append((name, exec_cmd, icon))
                    seen_names.add(name_low)
                    break

    # 1) Favoritos no topo (acesso rápido)
    print("Favoritos")
    print("Navegador,firefox-esr,firefox-esr")
    print("Gerenciador de Arquivos,pcmanfm,system-file-manager")
    print("Terminal,lxterminal,utilities-terminal")
    print("^sep()")

    # 2) Categorias principais (sem duplicatas)
    for key, label, icon in CATEGORY_PRIORITY:
        items = sorted(buckets[key], key=lambda x: x[0].lower())
        if not items:
            continue
        print(f"{label},^checkout({key}),{icon}")

    # 3) Submenu discreto de Configurações (Opção B)
    print("^sep()")
    print("Configurações,^checkout(CONFIG),preferences-system")

    # 4) Botões padrão de energia no rodapé
    print("^sep()")
    print("Encerrar sessão,openbox --exit,system-log-out")
    print("Reiniciar,systemctl reboot,system-reboot")
    print("Desligar,systemctl poweroff,system-shutdown")

    # Conteúdo das categorias
    for key, label, _ in CATEGORY_PRIORITY:
        items = sorted(buckets[key], key=lambda x: x[0].lower())
        if not items:
            continue
        print(f"\n^tag({key})")
        for name, exec_cmd, icon in items:
            safe_name = name.replace(",", " ")
            print(f"{safe_name},{exec_cmd},{icon}")

    # Conteúdo do submenu Configurações
    print("\n^tag(CONFIG)")
    print("Papel de Parede,azote,preferences-desktop-wallpaper")
    print("Monitor e Resolução,lxrandr,video-display")
    print("Aparência e Ícones,lxappearance,preferences-desktop-theme")
    print("Volume e Áudio,pavucontrol,audio-volume-high")
    print("Impressoras,system-config-printer,printer")
    print("Janelas do Openbox,obconf,preferences-system-windows")

if __name__ == "__main__":
    main()
PYEOF
  chmod +x "${bin_dir}/jgmenu-limpo.py"

  cat >"${jg_dir}/jgmenurc" <<EOF
tint2_look = 0
csv_cmd = python3 ${bin_dir}/jgmenu-limpo.py
position_mode = pointer
stay_alive = 1
icon_theme = Papirus-Dark
color_menu_bg = #2f343f 100
color_menu_border = #404552 100
color_norm_fg = #d3dae3 100
color_sel_bg = #5294e2 100
color_sel_fg = #ffffff 100
color_sep_fg = #404552 100
EOF
}

step_configure_openbox_tint2_gtk() {
  local ob_dir="${TARGET_HOME}/.config/openbox"
  local t2_dir="${TARGET_HOME}/.config/tint2"
  local gtk3_dir="${TARGET_HOME}/.config/gtk-3.0"
  mkdir -p "$ob_dir" "$t2_dir" "$gtk3_dir"

  # Openbox autostart (sem compositor, sem efeitos)
  cat >"${ob_dir}/autostart" <<'EOF'
# Papel de parede: usa o escolhido no Azote; se não existir, usa o padrão do Debian 13
if [ -f "$HOME/.azotebg" ]; then
  sh "$HOME/.azotebg" &
else
  DEFAULT_WP="/usr/share/images/desktop-base/default"
  if [ -e "$DEFAULT_WP" ]; then
    feh --bg-fill "$DEFAULT_WP" &
  else
    xsetroot -solid "#2b303b" &
  fi
fi

# Barra de tarefas
tint2 &

# Bandeja do sistema (rede e volume)
nm-applet &
volumeicon &

# Condicionais: Bluetooth e Bateria
command -v blueman-applet >/dev/null 2>&1 && blueman-applet &
command -v cbatticon >/dev/null 2>&1 && cbatticon &
EOF
  chmod +x "${ob_dir}/autostart"

  # Tint2: barra inferior escura, botão jgmenu, janelas abertas, systray e relógio com gsimplecal
  cat >"${t2_dir}/tint2rc" <<'EOF'
# Fundo da barra
rounded = 0
border_width = 0
background_color = #2f343f 100
border_color = #404552 100

# Botão normal de janela
rounded = 2
border_width = 0
background_color = #383c4a 100
border_color = #383c4a 100

# Botão ativo de janela
rounded = 2
border_width = 0
background_color = #5294e2 100
border_color = #5294e2 100

# Painel
panel_items = PTSC
panel_size = 100% 34
panel_margin = 0 0
panel_padding = 4 2 4
panel_background_id = 1
wm_menu = 0
panel_position = bottom center horizontal
panel_layer = top
autohide = 0

# Botão Menu (jgmenu)
button = new
button_icon = start-here
button_text = Menu
button_lclick_command = jgmenu_run
button_font = Sans Bold 9
button_font_color = #ffffff 100
button_padding = 6 0
button_background_id = 0

# Tarefas (janelas abertas)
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

# Bandeja do sistema (systray)
systray_padding = 6 4 6
systray_background_id = 0
systray_sort = ascending
systray_icon_size = 18

# Relógio com calendário popup (gsimplecal)
time1_format = %H:%M
time2_format = %d/%m/%Y
time1_font = Sans Bold 9
time2_font = Sans 7
clock_font_color = #d3dae3 100
clock_padding = 8 0
clock_background_id = 0
clock_lclick_command = gsimplecal
EOF

  # Tema escuro Arc-Dark + Papirus-Dark (GTK3 e GTK2)
  cat >"${gtk3_dir}/settings.ini" <<'EOF'
[Settings]
gtk-theme-name=Arc-Dark
gtk-icon-theme-name=Papirus-Dark
gtk-font-name=Sans 10
gtk-application-prefer-dark-theme=1
EOF

  cat >"${TARGET_HOME}/.gtkrc-2.0" <<'EOF'
gtk-theme-name="Arc-Dark"
gtk-icon-theme-name="Papirus-Dark"
gtk-font-name="Sans 10"
EOF

  chown -R "${TARGET_USER}:${TARGET_USER}" "${TARGET_HOME}/.config" "${TARGET_HOME}/.local" "${TARGET_HOME}/.gtkrc-2.0"
}

step_cleanup() {
  apt-get autoremove --purge -y
  apt-get clean
}

# ------------------------------------------------------------------------------
# Função principal (main)
# ------------------------------------------------------------------------------
main() {
  check_requirements

  echo -e "${C_BOLD}Instalador Debian 13 Mínimo (Openbox + Tint2 + Apps LXDE)${C_RESET}"
  echo -e "${C_DIM}Usuário alvo: ${TARGET_USER} | Log: ${LOG_FILE}${C_RESET}"
  echo ""

  run_step "Atualizando sistema"                     step_update_system
  run_step "Instalando base gráfica e temas"         step_install_base_desktop
  run_step "Instalando apps de escritório e codecs"  step_install_office_and_apps
  run_step "Detectando hardware e drivers"           step_install_hardware_conditional
  run_step "Configurando Flatpak e OnlyOffice"       step_install_flatpak_onlyoffice
  run_step "Configurando LightDM e Plymouth"         step_configure_lightdm_and_plymouth
  run_step "Configurando jgmenu (Favoritos + Op. B)" step_configure_jgmenu
  run_step "Configurando Openbox, Tint2 e GTK"       step_configure_openbox_tint2_gtk
  run_step "Limpando cache e pacotes órfãos"         step_cleanup

  echo ""
  echo -e "${C_GREEN}${C_BOLD}Instalação finalizada com sucesso!${C_RESET}"
  echo -e "Reinicie a máquina (${C_BOLD}sudo reboot${C_RESET}) para entrar no novo ambiente."
}

main "$@"
