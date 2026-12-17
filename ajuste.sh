cat > atualizar-maquina.sh <<'EOF'
#!/usr/bin/env bash
set -euo pipefail

echo "===> 1/5 Trocando vim por mousepad e removendo xterm..."
sudo apt-get purge -y vim vim-runtime xterm 2>/dev/null || true
sudo apt-get install -y --no-install-recommends mousepad
sudo apt-get autoremove -y

echo "===> 2/5 Verificando touchpad (apenas notebook)..."
if compgen -G "/sys/class/power_supply/BAT*" >/dev/null; then
  echo "Notebook detectado: instalando libinput e ativando toque para clicar..."
  sudo apt-get install -y --no-install-recommends xserver-xorg-input-libinput
  sudo mkdir -p /etc/X11/xorg.conf.d
  sudo tee /etc/X11/xorg.conf.d/30-touchpad.conf >/dev/null <<'TP_EOF'
Section "InputClass"
    Identifier "touchpad"
    Driver "libinput"
    MatchIsTouchpad "on"
    Option "Tapping" "on"
    Option "TappingButtonMap" "lrm"
    Option "NaturalScrolling" "false"
EndSection
TP_EOF
else
  echo "Desktop detectado: pulando configuração de touchpad."
fi

echo "===> 3/5 Atualizando jgmenu-limpo.py..."
mkdir -p "$HOME/.local/bin" "$HOME/.config/jgmenu"

cat >"$HOME/.local/bin/jgmenu-limpo.py" <<'PYEOF'
#!/usr/bin/env python3
import re
import configparser
from pathlib import Path

SEARCH_DIRS = [
    Path("/usr/share/applications"),
    Path("/var/lib/flatpak/exports/share/applications"),
    Path.home() / ".local/share/applications",
    Path.home() / ".local/share/flatpak/exports/share/applications",
]

CATEGORY_PRIORITY = [
    ("Office", "Escritório", "applications-office"),
    ("Network", "Internet", "applications-internet"),
    ("Graphics", "Gráficos", "applications-graphics"),
    ("AudioVideo", "Multimídia", "applications-multimedia"),
    ("Utility", "Utilitários", "applications-utilities"),
    ("System", "Sistema", "applications-system"),
]

IGNORED_CATEGORIES = {
    "Settings", "DesktopSettings", "HardwareSettings",
    "PackageManager", "X-GNOME-Settings-Panel", "X-LXDE-Settings"
}

HIDDEN_NAMES = {
    "azote", "lxrandr", "lxappearance", "pavucontrol",
    "system-config-printer", "obconf", "openbox",
    "xterm", "uxterm"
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

            if cats and cats.issubset(IGNORED_CATEGORIES):
                continue
            if "Settings" in cats and not (cats & {"Office", "Network", "Graphics", "AudioVideo"}):
                continue

            for key, _, _ in CATEGORY_PRIORITY:
                if key in cats:
                    buckets[key].append((name, exec_cmd, icon))
                    seen_names.add(name_low)
                    break

    if not any("firefox" in n.lower() for n, _, _ in buckets["Network"]):
        buckets["Network"].append(("Firefox ESR", "firefox-esr", "firefox-esr"))
    if not any("lxterminal" in n.lower() for n, _, _ in buckets["System"]):
        buckets["System"].append(("LXTerminal", "lxterminal", "utilities-terminal"))

    print("Favoritos")
    print("Navegador,firefox-esr,firefox-esr")
    print("Gerenciador de Arquivos,pcmanfm,system-file-manager")
    print("Terminal,lxterminal,utilities-terminal")
    print("^sep()")

    for key, label, icon in CATEGORY_PRIORITY:
        items = sorted(buckets[key], key=lambda x: x[0].lower())
        if not items:
            continue
        print(f"{label},^checkout({key}),{icon}")

    print("^sep()")
    print("Configurações,^checkout(CONFIG),preferences-system")

    print("^sep()")
    print("Encerrar sessão,openbox --exit,system-log-out")
    print("Reiniciar,systemctl reboot,system-reboot")
    print("Desligar,systemctl poweroff,system-shutdown")

    for key, label, _ in CATEGORY_PRIORITY:
        items = sorted(buckets[key], key=lambda x: x[0].lower())
        if not items:
            continue
        print(f"\n^tag({key})")
        for name, exec_cmd, icon in items:
            safe_name = name.replace(",", " ")
            print(f"{safe_name},{exec_cmd},{icon}")

    print("\n^tag(CONFIG)")
    print("Papel de Parede,azote,preferences-desktop-wallpaper")
    print("Barra de Tarefas (Tint2),tint2conf,preferences-system-windows")
    print("Monitor e Resolução,lxrandr,video-display")
    print("Aparência e Ícones,lxappearance,preferences-desktop-theme")
    print("Volume e Áudio,pavucontrol,audio-volume-high")
    print("Impressoras,system-config-printer,printer")
    print("Janelas do Openbox,obconf,preferences-system-windows")

if __name__ == "__main__":
    main()
PYEOF
chmod +x "$HOME/.local/bin/jgmenu-limpo.py"

echo "===> 4/5 Fixando jgmenu à esquerda e removendo texto 'Menu' do Tint2..."
cat >"$HOME/.config/jgmenu/jgmenurc" <<JGEOF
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
JGEOF

if [[ -f "$HOME/.config/tint2/tint2rc" ]]; then
  sed -i '/^button_text/d' "$HOME/.config/tint2/tint2rc"
  sed -i 's|^button_lclick_command = .*|button_lclick_command = jgmenu_run|' "$HOME/.config/tint2/tint2rc"
fi

echo "===> 5/5 Reiniciando jgmenu, Tint2 e ícones da bandeja..."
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

echo ""
echo "[✓] Atualizações aplicadas! Se for notebook, encerre a sessão e entre novamente para ativar o toque no touchpad."
EOF
chmod +x atualizar-maquina.sh && ./atualizar-maquina.sh
