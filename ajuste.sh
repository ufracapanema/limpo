bash -c '
set -euo pipefail

echo "===> 1/2 Atualizando jgmenu-limpo.py para ignorar programas removidos..."
cat > "$HOME/.local/bin/jgmenu-limpo.py" <<'\''PYEOF'\''
#!/usr/bin/env python3
import re
import shlex
import shutil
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

def executable_exists(exec_cmd: str) -> bool:
    try:
        parts = shlex.split(exec_cmd)
    except ValueError:
        parts = exec_cmd.split()
    if not parts:
        return False
    cmd = parts[0]
    if cmd == "env" and len(parts) > 1:
        for p in parts[1:]:
            if "=" not in p:
                cmd = p
                break
    if cmd.startswith("/"):
        return Path(cmd).exists()
    return shutil.which(cmd) is not None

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
    if not executable_exists(exec_cmd):
        return None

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

    if shutil.which("firefox-esr") and not any("firefox" in n.lower() for n, _, _ in buckets["Network"]):
        buckets["Network"].append(("Firefox ESR", "firefox-esr", "firefox-esr"))
    if shutil.which("lxterminal") and not any("lxterminal" in n.lower() for n, _, _ in buckets["System"]):
        buckets["System"].append(("LXTerminal", "lxterminal", "utilities-terminal"))

    print("Favoritos")
    if shutil.which("firefox-esr"):
        print("Navegador,firefox-esr,firefox-esr")
    if shutil.which("pcmanfm"):
        print("Gerenciador de Arquivos,pcmanfm,system-file-manager")
    if shutil.which("lxterminal"):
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
    for label, cmd, icon in [
        ("Papel de Parede", "azote", "preferences-desktop-wallpaper"),
        ("Barra de Tarefas (Tint2)", "tint2conf", "preferences-system-windows"),
        ("Monitor e Resolução", "lxrandr", "video-display"),
        ("Aparência e Ícones", "lxappearance", "preferences-desktop-theme"),
        ("Volume e Áudio", "pavucontrol", "audio-volume-high"),
        ("Impressoras", "system-config-printer", "printer"),
        ("Janelas do Openbox", "obconf", "preferences-system-windows"),
    ]:
        if shutil.which(cmd):
            print(f"{label},{cmd},{icon}")

if __name__ == "__main__":
    main()
PYEOF
chmod +x "$HOME/.local/bin/jgmenu-limpo.py"
pkill -9 jgmenu 2>/dev/null || true

echo "===> 2/2 Configurando Openbox para centralizar todas as janelas..."
mkdir -p "$HOME/.config/openbox"
if [[ ! -f "$HOME/.config/openbox/rc.xml" && -f /etc/xdg/openbox/rc.xml ]]; then
  cp /etc/xdg/openbox/rc.xml "$HOME/.config/openbox/rc.xml"
fi

if [[ -f "$HOME/.config/openbox/rc.xml" ]]; then
  sed -i "s|<policy>Smart</policy>|<policy>Center</policy>|g" "$HOME/.config/openbox/rc.xml"
  openbox --reconfigure
fi

echo "[✓] Pronto! Programas removidos não aparecem mais e janelas agora abrem centralizadas."
'
