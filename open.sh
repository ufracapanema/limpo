#!/bin/sh
# Instalador LXDE-core para Debian 13 (trixie).
#
#   curl -fsSL https://raw.githubusercontent.com/SEU_USUARIO/SEU_REPO/refs/heads/main/install-lxde.sh | sh
#   curl -fsSL https://raw.githubusercontent.com/SEU_USUARIO/SEU_REPO/refs/heads/main/install-lxde.sh | sh -s -- --yes --user joao
#
# Tudo fica dentro de main(), chamada na última linha, para que um download
# interrompido não execute nada pela metade.
set -eu

INSTALLER_VERSION=1
PLYMOUTH_THEME="bgrt"
ASSUME_YES=0
TARGET_USER=""
SUDO=""
CHANGES=""

# Pacotes principais
BASE_PKGS="sudo lxde-core xorg lightdm lightdm-gtk-greeter network-manager network-manager-gnome
 polkitd lxpolkit gvfs gvfs-backends pulseaudio pavucontrol lxterminal mousepad xdg-user-dirs
 lxappearance numix-gtk-theme papirus-icon-theme evince firefox-esr firefox-esr-l10n-pt-br"

PRINT_PKGS="cups cups-client cups-bsd system-config-printer foomatic-db printer-driver-all"

ARCHIVE_PKGS="xarchiver zip unzip p7zip-full tar gzip bzip2 xz-utils zstd lz4 cabextract cpio unrar-free"

PLYMOUTH_PKGS="plymouth plymouth-themes"

# ---------------------------------------------------------------- saída

setup_colors() {
    if [ -t 1 ] && [ -z "${NO_COLOR:-}" ] && [ "${TERM:-dumb}" != dumb ]; then
        C_B=$(printf '\033[1m'); C_R=$(printf '\033[31m'); C_G=$(printf '\033[32m')
        C_Y=$(printf '\033[33m'); C_C=$(printf '\033[36m'); C_0=$(printf '\033[0m')
    else
        C_B=""; C_R=""; C_G=""; C_Y=""; C_C=""; C_0=""
    fi
}

say()  { printf '%s\n' "$*"; }
step() { printf '%s==>%s %s%s%s\n' "$C_C" "$C_0" "$C_B" "$*" "$C_0"; }
ok()   { printf '  %sok%s  %s\n' "$C_G" "$C_0" "$*"; }
warn() { printf '%saviso:%s %s\n' "$C_Y" "$C_0" "$*" >&2; }
die()  { printf '%serro:%s %s\n' "$C_R" "$C_0" "$*" >&2; exit 1; }

changed() {
    CHANGES="$CHANGES
  - $*"
}

usage() {
    cat <<EOF
Instalador LXDE-core para Debian 13 (trixie), versão $INSTALLER_VERSION

Uso:
  curl -fsSL <URL_RAW_DO_SCRIPT> | sh
  curl -fsSL <URL_RAW_DO_SCRIPT> | sh -s -- [opções]
  sh install-lxde.sh [opções]

Opções:
  -y, --yes             não pede confirmação
  --user NOME           usuário para configurar (sudo, lpadmin e temas)
  --plymouth TEMA       tema do Plymouth (padrão: bgrt)
  -h, --help            mostra esta ajuda
EOF
}

# ---------------------------------------------------------------- helpers

as_root() {
    if [ "$(id -u)" -eq 0 ]; then "$@"; else sudo "$@"; fi
}

ask() {
    if [ "$ASSUME_YES" = 1 ]; then return "${2:-0}"; fi
    if ! (: </dev/tty) 2>/dev/null; then
        die "sem terminal interativo para perguntar \"$1\"; execute com --yes"
    fi
    printf '%s%s%s [s/N] ' "$C_B" "$1" "$C_0" >/dev/tty
    read -r answer </dev/tty || answer=""
    case "$answer" in
        s|S|sim|SIM|y|Y|yes|YES) return 0 ;;
        *) return 1 ;;
    esac
}

os_field() {
    sed -n "s/^$1=//p" /etc/os-release 2>/dev/null | head -n 1 | sed 's/^"//; s/"$//'
}

regular_users() {
    getent passwd | awk -F: '$3 >= 1000 && $3 < 60000 && $7 !~ /(nologin|false)$/ { print $1 }'
}

# ---------------------------------------------------------------- verificações

check_os() {
    [ -r /etc/os-release ] || die "não foi possível ler /etc/os-release"
    os_id=$(os_field ID)
    code=$(os_field VERSION_CODENAME)
    name=$(os_field PRETTY_NAME)
    if [ "$os_id" = debian ] && [ "$code" = trixie ]; then
        ok "sistema: $name"
        return
    fi
    warn "${name:-desconhecido} não é Debian 13 (trixie); continuando mesmo assim."
}

check_root() {
    if [ "$(id -u)" -eq 0 ]; then
        SUDO=""
        ok "executando como root"
        return
    fi
    command -v sudo >/dev/null 2>&1 || die "execute como root (#) ou instale o sudo"
    sudo true || die "sudo não concedeu permissão de administrador"
    SUDO="sudo"
    ok "privilégios obtidos via sudo"
}

check_disk() {
    free_kb=$(df -Pk /var 2>/dev/null | awk 'NR == 2 { print $4 }')
    [ -n "$free_kb" ] || { warn "não foi possível medir espaço livre"; return; }
    if [ "$free_kb" -lt 1572864 ]; then
        die "é necessário pelo menos 1.5 GB livre em /var (disponível: $((free_kb / 1024)) MB)."
    fi
    ok "espaço livre em /var: $((free_kb / 1024)) MB"
}

pick_user() {
    if [ -z "$TARGET_USER" ]; then
        if [ "$(id -u)" -ne 0 ]; then
            TARGET_USER=$(id -un)
        elif [ -n "${SUDO_USER:-}" ] && [ "$SUDO_USER" != root ]; then
            TARGET_USER=$SUDO_USER
        else
            who=$(logname 2>/dev/null || true)
            if [ -n "$who" ] && [ "$who" != root ] && getent passwd "$who" >/dev/null 2>&1; then
                TARGET_USER=$who
            elif [ "$(regular_users | wc -l)" -eq 1 ]; then
                TARGET_USER=$(regular_users)
            fi
        fi
    fi

    if [ -n "$TARGET_USER" ]; then
        getent passwd "$TARGET_USER" >/dev/null 2>&1 || die "usuário $TARGET_USER não existe"
        ok "usuário alvo: $TARGET_USER"
    else
        warn "nenhum usuário comum detectado (use --user NOME para configurar sudo/temas)."
    fi
}

# ---------------------------------------------------------------- etapas

install_packages() {
    export DEBIAN_FRONTEND=noninteractive

    step "Atualizando lista de pacotes e sistema"
    as_root apt-get update -y
    as_root apt-get upgrade -y
    ok "sistema atualizado"

    step "Instalando LXDE-core, temas, PDF e Firefox ESR"
    # shellcheck disable=SC2086
    as_root apt-get install -y --no-install-recommends $BASE_PKGS
    ok "lxde-core e aplicativos base instalados"
    changed "LXDE-core, LightDM, Firefox ESR, Evince, Numix e Papirus instalados"

    step "Instalando serviços de impressão (CUPS)"
    # shellcheck disable=SC2086
    as_root apt-get install -y --no-install-recommends $PRINT_PKGS || warn "algum pacote de impressão falhou"
    as_root systemctl enable cups || true
    ok "CUPS habilitado"
    changed "Serviços de impressão (CUPS) instalados"

    step "Instalando compactadores e Xarchiver"
    # shellcheck disable=SC2086
    as_root apt-get install -y --no-install-recommends $ARCHIVE_PKGS || warn "algum compactador falhou"
    as_root apt-get install -y unrar 2>/dev/null || true
    ok "utilitários de compactação instalados"
    changed "Xarchiver e compactadores instalados"

    step "Instalando Plymouth (tema: $PLYMOUTH_THEME)"
    # shellcheck disable=SC2086
    as_root apt-get install -y --no-install-recommends $PLYMOUTH_PKGS || warn "falha ao instalar plymouth"
    if command -v plymouth-set-default-theme >/dev/null 2>&1; then
        if plymouth-set-default-theme --list | grep -qx "$PLYMOUTH_THEME"; then
            as_root plymouth-set-default-theme -R "$PLYMOUTH_THEME"
            ok "tema do Plymouth definido para $PLYMOUTH_THEME"
            changed "Plymouth configurado com o tema $PLYMOUTH_THEME"
        else
            warn "tema '$PLYMOUTH_THEME' não encontrado (use: plymouth-set-default-theme --list)"
        fi
    fi
}

setup_hardware() {
    step "Detectando hardware (VM vs física e geração da CPU)"
    virt_type=$(systemd-detect-virt 2>/dev/null || echo "none")

    if [ "$virt_type" != "none" ]; then
        ok "máquina virtual detectada: $virt_type"
        case "$virt_type" in
            kvm|qemu)
                as_root apt-get install -y --no-install-recommends qemu-guest-agent spice-vdagent || true ;;
            vmware)
                as_root apt-get install -y --no-install-recommends open-vm-tools-desktop || true ;;
            oracle)
                as_root apt-get install -y --no-install-recommends virtualbox-guest-x11 virtualbox-guest-utils || true ;;
            microsoft)
                as_root apt-get install -y --no-install-recommends hyperv-daemons || true ;;
        esac
        changed "Agente de VM ($virt_type) verificado"
        return
    fi

    cpu_vendor=$(awk -F: '/vendor_id/{print $2; exit}' /proc/cpuinfo | xargs || echo "unknown")
    cpu_flags=$(awk -F: '/flags/{print $2; exit}' /proc/cpuinfo || echo "")

    if [ "$cpu_vendor" = "GenuineIntel" ]; then
        as_root apt-get install -y intel-microcode 2>/dev/null || true
    elif [ "$cpu_vendor" = "AuthenticAMD" ]; then
        as_root apt-get install -y amd64-microcode 2>/dev/null || true
    fi

    if echo "$cpu_flags" | grep -qw "avx2"; then
        ok "CPU moderna (AVX2): instalando aceleração de vídeo"
        as_root apt-get install -y --no-install-recommends mesa-va-drivers mesa-vulkan-drivers lm-sensors || true
        if [ "$cpu_vendor" = "GenuineIntel" ]; then
            as_root apt-get install -y --no-install-recommends intel-media-va-driver thermald || true
        fi
        changed "Drivers de aceleração para CPU moderna instalados"
    else
        ok "CPU antiga (sem AVX2): ativando zram-tools"
        as_root apt-get install -y --no-install-recommends zram-tools libgl1-mesa-dri || true
        if [ -f /etc/default/zramswap ]; then
            as_root sed -i 's/^#*ALGO=.*/ALGO=lz4/' /etc/default/zramswap || true
            as_root systemctl enable zramswap 2>/dev/null || true
        fi
        changed "zram-tools ativado para CPU antiga"
    fi
}

setup_themes() {
    step "Limpando temas extras e aplicando Numix + Papirus-Dark"

    if [ -d /usr/share/themes ]; then
        for theme in /usr/share/themes/*; do
            [ -e "$theme" ] || continue
            case "$(basename "$theme")" in
                Numix*|Default|Raleigh|Emacs) ;;
                *) as_root rm -rf "$theme" ;;
            esac
        done
    fi

    if [ -d /usr/share/icons ]; then
        for icon in /usr/share/icons/*; do
            [ -e "$icon" ] || continue
            case "$(basename "$icon")" in
                Papirus*|hicolor|default|locolor|DMZ-*|Adwaita) ;;
                *) as_root rm -rf "$icon" ;;
            esac
        done
    fi

    as_root gtk-update-icon-cache -f /usr/share/icons/Papirus-Dark 2>/dev/null || true

    # GTK 2 global
    as_root mkdir -p /etc/gtk-2.0
    as_root tee /etc/gtk-2.0/gtkrc >/dev/null <<'EOF'
gtk-theme-name="Numix"
gtk-icon-theme-name="Papirus-Dark"
gtk-font-name="Sans 10"
gtk-cursor-theme-name="Adwaita"
EOF

    # GTK 3 global (sem aspas em gtk-font-name)
    as_root mkdir -p /etc/gtk-3.0
    as_root tee /etc/gtk-3.0/settings.ini >/dev/null <<'EOF'
[Settings]
gtk-theme-name=Numix
gtk-icon-theme-name=Papirus-Dark
gtk-application-prefer-dark-theme=1
gtk-font-name=Sans 10
gtk-cursor-theme-name=Adwaita
EOF

    # Openbox: altera APENAS <name> dentro de <theme>...</theme>
    if [ -f /etc/xdg/openbox/rc.xml ]; then
        as_root sed -i '/<theme>/,/<\/theme>/ s|<name>[^<]*</name>|<name>Numix</name>|' /etc/xdg/openbox/rc.xml
    fi

    ok "temas globais aplicados"
    changed "Tema Numix, ícones Papirus-Dark e Openbox configurados"
}

setup_system() {
    step "Configurando LightDM, Firefox ESR e teclado ABNT2"

    if [ -f /etc/lightdm/lightdm-gtk-greeter.conf ]; then
        as_root sed -i 's/^#*theme-name=.*/theme-name=Numix/' /etc/lightdm/lightdm-gtk-greeter.conf || true
        as_root sed -i 's/^#*icon-theme-name=.*/icon-theme-name=Papirus-Dark/' /etc/lightdm/lightdm-gtk-greeter.conf || true
    fi

    # Exibe lista de usuários na tela de login do LightDM
    as_root mkdir -p /etc/lightdm/lightdm.conf.d
    as_root tee /etc/lightdm/lightdm.conf.d/50-show-users.conf >/dev/null <<'EOF'
[Seat:*]
greeter-hide-users=false
EOF

    as_root systemctl enable lightdm
    ok "LightDM habilitado com lista de usuários"

    if command -v firefox-esr >/dev/null 2>&1; then
        as_root update-alternatives --set x-www-browser /usr/bin/firefox-esr 2>/dev/null || true
    fi

    if command -v localectl >/dev/null 2>&1; then
        as_root localectl set-x11-keymap br abnt2 || true
    fi
    xdg-user-dirs-update || true

    as_root apt-get autoremove -y
    as_root apt-get clean
    ok "configurações finais e limpeza concluídas"
}

setup_user() {
    [ -n "$TARGET_USER" ] || return 0
    step "Configurando usuário: $TARGET_USER"

    as_root usermod -aG sudo,lpadmin "$TARGET_USER"
    ok "$TARGET_USER adicionado aos grupos sudo e lpadmin"

    user_home=$(getent passwd "$TARGET_USER" | cut -d: -f6)
    if [ -n "$user_home" ] && [ -d "$user_home" ]; then
        as_root mkdir -p "$user_home/.config/gtk-3.0" "$user_home/.config/openbox"
        as_root cp -f /etc/gtk-3.0/settings.ini "$user_home/.config/gtk-3.0/settings.ini"
        as_root cp -f /etc/gtk-2.0/gtkrc "$user_home/.gtkrc-2.0"
        [ -f /etc/xdg/openbox/rc.xml ] && as_root cp -f /etc/xdg/openbox/rc.xml "$user_home/.config/openbox/rc.xml"
        as_root chown -R "$TARGET_USER:$TARGET_USER" "$user_home/.config/gtk-3.0" "$user_home/.config/openbox" "$user_home/.gtkrc-2.0"
        ok "arquivos de tema copiados para $user_home"
    fi
    changed "Usuário $TARGET_USER adicionado aos grupos sudo e lpadmin"
}

# ---------------------------------------------------------------- main

main() {
    setup_colors

    while [ $# -gt 0 ]; do
        case "$1" in
            -y|--yes) ASSUME_YES=1 ;;
            --user)
                shift
                [ $# -gt 0 ] || die "--user exige um nome de usuário"
                TARGET_USER="$1"
                ;;
            --plymouth)
                shift
                [ $# -gt 0 ] || die "--plymouth exige o nome do tema"
                PLYMOUTH_THEME="$1"
                ;;
            -h|--help) usage; exit 0 ;;
            *) die "opção desconhecida: $1 (use --help)" ;;
        esac
        shift
    done

    step "Verificando sistema"
    check_os
    check_root
    check_disk
    pick_user

    if ! ask "Iniciar a instalação do LXDE-core com essas configurações?" 0; then
        say "Instalação cancelada."
        exit 0
    fi

    install_packages
    setup_hardware
    setup_themes
    setup_system
    setup_user

    say ""
    printf '%sConcluído.%s Alterações realizadas:%s\n' "$C_G" "$C_0" "$CHANGES"
    say ""
    say "Reinicie o sistema (reboot) para iniciar o LXDE."
}

main "$@"
