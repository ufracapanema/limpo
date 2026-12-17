#!/usr/bin/env bash
set -euo pipefail

# ------------------------------------------------------------------------------
# 1. Verificação de privilégios
# ------------------------------------------------------------------------------
if [ "$EUID" -ne 0 ]; then
  if command -v sudo >/dev/null 2>&1; then
    SUDO="sudo"
  else
    echo "Erro: execute como root (#) ou instale o sudo." >&2
    exit 1
  fi
else
  SUDO=""
fi

export DEBIAN_FRONTEND=noninteractive

echo "==> Atualizando lista de pacotes e sistema..."
$SUDO apt-get update -y
$SUDO apt-get upgrade -y

# ------------------------------------------------------------------------------
# 2. Pacotes base: LXDE-core, Xorg, LightDM, áudio, rede, sudo, navegador
# ------------------------------------------------------------------------------
echo "==> Instalando lxde-core, navegador e componentes básicos..."
$SUDO apt-get install -y --no-install-recommends \
  sudo \
  lxde-core \
  xorg \
  lightdm \
  lightdm-gtk-greeter \
  network-manager \
  network-manager-gnome \
  polkitd \
  lxpolkit \
  gvfs \
  gvfs-backends \
  pulseaudio \
  pavucontrol \
  lxterminal \
  mousepad \
  xdg-user-dirs \
  lxappearance \
  numix-gtk-theme \
  papirus-icon-theme \
  evince \
  firefox-esr \
  firefox-esr-l10n-pt-br

# ------------------------------------------------------------------------------
# 3. Serviços de impressão (CUPS + drivers + interface gráfica)
# ------------------------------------------------------------------------------
echo "==> Instalando serviços de impressão..."
$SUDO apt-get install -y --no-install-recommends \
  cups \
  cups-client \
  cups-bsd \
  system-config-printer \
  foomatic-db \
  printer-driver-all || true

$SUDO systemctl enable cups || true

# ------------------------------------------------------------------------------
# 4. Compactação / descompactação + interface gráfica (Xarchiver)
# ------------------------------------------------------------------------------
echo "==> Instalando utilitários de arquivo compactado e Xarchiver..."
$SUDO apt-get install -y --no-install-recommends \
  xarchiver \
  zip \
  unzip \
  p7zip-full \
  tar \
  gzip \
  bzip2 \
  xz-utils \
  zstd \
  lz4 \
  cabextract \
  cpio \
  unrar-free || true

# Tenta instalar o 'unrar' proprietário caso o repositório non-free esteja ativo
$SUDO apt-get install -y unrar 2>/dev/null || true

# ------------------------------------------------------------------------------
# 5. Detecção de Máquina Virtual e Geração do Processador
# ------------------------------------------------------------------------------
echo "==> Analisando ambiente (VM vs Física) e geração da CPU..."
VIRT_TYPE="$(systemd-detect-virt 2>/dev/null || echo "none")"

if [ "$VIRT_TYPE" != "none" ]; then
  echo "--> Máquina virtual detectada: $VIRT_TYPE"
  case "$VIRT_TYPE" in
    kvm|qemu)
      $SUDO apt-get install -y --no-install-recommends qemu-guest-agent spice-vdagent || true
      ;;
    vmware)
      $SUDO apt-get install -y --no-install-recommends open-vm-tools-desktop || true
      ;;
    oracle)
      $SUDO apt-get install -y --no-install-recommends virtualbox-guest-x11 virtualbox-guest-utils || true
      ;;
    microsoft)
      $SUDO apt-get install -y --no-install-recommends hyperv-daemons || true
      ;;
    *)
      echo "--> VM genérica ($VIRT_TYPE): nenhum guest agent específico selecionado."
      ;;
  esac
else
  echo "--> Máquina física detectada."
  CPU_VENDOR="$(awk -F: '/vendor_id/{print $2; exit}' /proc/cpuinfo | xargs || echo "unknown")"
  CPU_FLAGS="$(awk -F: '/flags/{print $2; exit}' /proc/cpuinfo || echo "")"

  # Instala microcode se disponível nos repositórios (depende de non-free-firmware no Debian)
  if [ "$CPU_VENDOR" = "GenuineIntel" ]; then
    echo "--> CPU Intel detectada."
    $SUDO apt-get install -y intel-microcode 2>/dev/null || true
  elif [ "$CPU_VENDOR" = "AuthenticAMD" ]; then
    echo "--> CPU AMD detectada."
    $SUDO apt-get install -y amd64-microcode 2>/dev/null || true
  fi

  # Classificação por geração/recursos da CPU usando a flag avx2
  if echo "$CPU_FLAGS" | grep -qw "avx2"; then
    echo "--> CPU mais nova (AVX2 suportado): instalando aceleração de vídeo e energia..."
    $SUDO apt-get install -y --no-install-recommends \
      mesa-va-drivers \
      mesa-vulkan-drivers \
      lm-sensors || true
    if [ "$CPU_VENDOR" = "GenuineIntel" ]; then
      $SUDO apt-get install -y --no-install-recommends intel-media-va-driver thermald || true
    fi
  else
    echo "--> CPU mais antiga (sem AVX2): otimizando para baixo consumo de RAM..."
    $SUDO apt-get install -y --no-install-recommends \
      zram-tools \
      libgl1-mesa-dri || true
    if [ -f /etc/default/zramswap ]; then
      $SUDO sed -i 's/^#*ALGO=.*/ALGO=lz4/' /etc/default/zramswap || true
      $SUDO systemctl enable zramswap 2>/dev/null || true
    fi
  fi
fi

# ------------------------------------------------------------------------------
# 6. Limpeza de temas extras (mantém apenas Numix e Papirus + fallbacks essenciais)
# ------------------------------------------------------------------------------
echo "==> Limpando temas GTK/Openbox extras (mantendo apenas Numix)..."
if [ -d /usr/share/themes ]; then
  for theme in /usr/share/themes/*; do
    [ -e "$theme" ] || continue
    name="$(basename "$theme")"
    case "$name" in
      Numix*|Default|Raleigh|Emacs)
        ;;
      *)
        $SUDO rm -rf "$theme"
        ;;
    esac
  done
fi

echo "==> Limpando temas de ícones extras (mantendo apenas Papirus e fallbacks)..."
if [ -d /usr/share/icons ]; then
  for icon in /usr/share/icons/*; do
    [ -e "$icon" ] || continue
    name="$(basename "$icon")"
    case "$name" in
      Papirus*|hicolor|default|locolor|DMZ-*|Adwaita)
        ;;
      *)
        $SUDO rm -rf "$icon"
        ;;
    esac
  done
fi

# Atualiza cache de ícones do Papirus
$SUDO gtk-update-icon-cache -f /usr/share/icons/Papirus-Dark 2>/dev/null || true

# ------------------------------------------------------------------------------
# 7. Define Numix (preferindo escuro) e Papirus-Dark como padrão do sistema
# ------------------------------------------------------------------------------
echo "==> Configurando Numix e Papirus-Dark como padrão do sistema..."

# GTK 2 (global)
$SUDO tee /etc/gtk-2.0/gtkrc >/dev/null <<'EOF'
gtk-theme-name="Numix"
gtk-icon-theme-name="Papirus-Dark"
gtk-font-name="Sans 10"
gtk-cursor-theme-name="Adwaita"
EOF

# GTK 3 (global)
$SUDO mkdir -p /etc/gtk-3.0
$SUDO tee /etc/gtk-3.0/settings.ini >/dev/null <<'EOF'
[Settings]
gtk-theme-name=Numix
gtk-icon-theme-name=Papirus-Dark
gtk-application-prefer-dark-theme=1
gtk-font-name="Sans 10"
gtk-cursor-theme-name=Adwaita
EOF

# Openbox (global) — define o tema de janela como Numix
if [ -f /etc/xdg/openbox/rc.xml ]; then
  $SUDO sed -i 's|<name>[^<]*</name>|<name>Numix</name>|' /etc/xdg/openbox/rc.xml || true
fi

# LightDM (tela de login com Numix e Papirus-Dark)
if [ -f /etc/lightdm/lightdm-gtk-greeter.conf ]; then
  $SUDO sed -i 's/^#*theme-name=.*/theme-name=Numix/' /etc/lightdm/lightdm-gtk-greeter.conf || true
  $SUDO sed -i 's/^#*icon-theme-name=.*/icon-theme-name=Papirus-Dark/' /etc/lightdm/lightdm-gtk-greeter.conf || true
fi

# ------------------------------------------------------------------------------
# 8. Define Firefox ESR como navegador padrão do sistema
# ------------------------------------------------------------------------------
if command -v firefox-esr >/dev/null 2>&1; then
  $SUDO update-alternatives --set x-www-browser /usr/bin/firefox-esr 2>/dev/null || true
fi

# ------------------------------------------------------------------------------
# 9. Usuário no grupo sudo (e lpadmin para gerenciar impressoras)
# ------------------------------------------------------------------------------
echo "==> Configurando permissões de usuário..."
read -rp "Digite o nome do usuário para adicionar aos grupos sudo e lpadmin (Enter para pular): " TARGET_USER < /dev/tty || true

if [ -n "$TARGET_USER" ]; then
  if id "$TARGET_USER" >/dev/null 2>&1; then
    $SUDO usermod -aG sudo,lpadmin "$TARGET_USER"
    echo "Usuário '$TARGET_USER' adicionado aos grupos sudo e lpadmin!"

    USER_HOME="$(getent passwd "$TARGET_USER" | cut -d: -f6)"
    if [ -n "$USER_HOME" ] && [ -d "$USER_HOME" ]; then
      $SUDO mkdir -p "$USER_HOME/.config/gtk-3.0" "$USER_HOME/.config/openbox"
      $SUDO cp -f /etc/gtk-3.0/settings.ini "$USER_HOME/.config/gtk-3.0/settings.ini"
      $SUDO cp -f /etc/gtk-2.0/gtkrc "$USER_HOME/.gtkrc-2.0"
      if [ -f /etc/xdg/openbox/rc.xml ]; then
        $SUDO cp -f /etc/xdg/openbox/rc.xml "$USER_HOME/.config/openbox/rc.xml"
      fi
      $SUDO chown -R "$TARGET_USER:$TARGET_USER" "$USER_HOME/.config/gtk-3.0" "$USER_HOME/.config/openbox" "$USER_HOME/.gtkrc-2.0"
    fi
  else
    echo "Aviso: usuário '$TARGET_USER' não existe no sistema." >&2
  fi
fi

# ------------------------------------------------------------------------------
# 10. Ajustes finais: pastas, teclado ABNT2, LightDM e limpeza
# ------------------------------------------------------------------------------
xdg-user-dirs-update || true

if command -v localectl >/dev/null 2>&1; then
  $SUDO localectl set-x11-keymap br abnt2 || true
fi

$SUDO systemctl enable lightdm
$SUDO apt-get autoremove -y
$SUDO apt-get clean

echo ""
echo "Instalação concluída! Reinicie o sistema para entrar no LXDE."
