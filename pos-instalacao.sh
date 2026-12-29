#!/usr/bin/env bash
# =====================================================================
# Pós-instalação do Arch no pendrive (rodar como seu usuário, NÃO como root)
# Revise este script inteiro antes de rodar. Ele instala pacotes,
# clona seus dotfiles e pode adicionar o repositório do BlackArch.
# Pode rodar de novo sem problema: o que já existe é pulado.
# Uso: bash pos-instalacao.sh
# =====================================================================
set -euo pipefail

# ---------- Configure aqui ----------
# URL do seu repositório de dotfiles (Hyprland, Kitty etc.). Vazio = pula.
DOTFILES_REPO="https://github.com/Andr3wGustavo/.dotfiles.git"
# HTTPS clona sem chave SSH. Se o repo for privado, rode antes: gh auth login
# Depois de configurar sua chave SSH, pode trocar por: git@github.com:Andr3wGustavo/.dotfiles.git
DOTFILES_DIR="$HOME/dotfiles"
# Pastas do repo para aplicar com GNU Stow (se o repo usar Stow)
STOW_PACKAGES=(hypr kitty)
# Instalar ferramentas extras? (s/n)
INSTALAR_DEV="s"
INSTALAR_SEGURANCA="s"
INSTALAR_FLATPAK="s"
INSTALAR_PRIVACIDADE="s"
INSTALAR_MONITORAMENTO="s"
# ------------------------------------

info()  { printf '\n\033[1;34m==> %s\033[0m\n' "$*"; }
aviso() { printf '\033[1;33m[!] %s\033[0m\n' "$*"; }
confirmar() { read -r -p "$1 [s/N] " r; [[ "$r" =~ ^[sS]$ ]]; }

if [[ $EUID -eq 0 ]]; then
  echo "Rode como seu usuário comum (com sudo), não como root."; exit 1
fi

# Pede a senha do sudo uma vez e mantém válida até o script acabar
sudo -v
while true; do sudo -n true; sleep 50; kill -0 "$$" || exit; done 2>/dev/null &

# 1) Sistema atualizado ------------------------------------------------
info "Atualizando o sistema"
sudo pacman -Syu --noconfirm

# 2) Base para compilar e o AUR helper yay ------------------------------
info "Instalando git e base-devel"
sudo pacman -S --needed --noconfirm git base-devel less

USAR_AUR="n"
aviso "O AUR é mantido por qualquer pessoa. Em 2026, mais de 1.500 pacotes do AUR foram sequestrados com malware."
aviso "Os repositórios oficiais do Arch não foram afetados. Aqui o AUR só serve para o yay, o Dropbox, o RustDesk e o AnyDesk."
if confirmar "Usar o AUR (yay, Dropbox, RustDesk e AnyDesk)?"; then USAR_AUR="s"; fi

if [[ "$USAR_AUR" == "s" ]] && ! command -v yay >/dev/null 2>&1; then
  info "Instalando o yay (AUR helper)"
  tmp=$(mktemp -d)
  git clone https://aur.archlinux.org/yay-bin.git "$tmp/yay-bin"
  less "$tmp/yay-bin/PKGBUILD"   # leia antes; aperte q para sair
  if confirmar "O PKGBUILD do yay-bin parece normal (sem npm/bun install nem curl | sh)?"; then
    (cd "$tmp/yay-bin" && makepkg -si --noconfirm)
  else
    USAR_AUR="n"
  fi
  rm -rf "$tmp"
fi

# 3) Desktop: Hyprland + Kitty e o básico para funcionar -----------------
info "Instalando Hyprland, Kitty, áudio e fontes"
sudo pacman -S --needed --noconfirm \
  hyprland kitty xdg-desktop-portal-hyprland waybar wofi \
  pipewire pipewire-pulse wireplumber \
  noto-fonts noto-fonts-emoji ttf-jetbrains-mono-nerd stow pacman-contrib
sudo systemctl enable --now paccache.timer   # limpa o cache de pacotes toda semana

# 5) Dotfiles ------------------------------------------------------------
if [[ -n "$DOTFILES_REPO" ]]; then
  if [[ ! -d "$DOTFILES_DIR/.git" ]]; then
    info "Clonando dotfiles"
    git clone "$DOTFILES_REPO" "$DOTFILES_DIR"
  else
    info "Dotfiles já clonados, atualizando"
    git -C "$DOTFILES_DIR" pull --ff-only
  fi
  for pkg in "${STOW_PACKAGES[@]}"; do
    [[ -d "$DOTFILES_DIR/$pkg" ]] || { aviso "Pasta $pkg não existe no repo, pulando"; continue; }
    alvo="$HOME/.config/$pkg"
    if [[ -e "$alvo" && ! -L "$alvo" ]]; then
      if confirmar "Já existe $alvo. Mover para $alvo.bak e aplicar o do repo?"; then
        mv "$alvo" "$alvo.bak.$(date +%s)"
      else
        continue
      fi
    fi
    stow -d "$DOTFILES_DIR" -t "$HOME" "$pkg"
  done
else
  aviso "DOTFILES_REPO vazio: pulei os dotfiles. Preencha no topo do script."
fi

# 4) Seus aplicativos ----------------------------------------------------
info "Aplicativos dos repositórios oficiais"
sudo pacman -S --needed --noconfirm \
  vivaldi chromium bitwarden obsidian telegram-desktop \
  torbrowser-launcher electron opencode anki

if [[ "$USAR_AUR" == "s" ]] && command -v yay >/dev/null 2>&1; then
  info "Dropbox pelo AUR: o yay vai mostrar o PKGBUILD, leia antes de aceitar"
  yay -S --needed dropbox
  # Acesso remoto: os dois vêm do AUR. O AnyDesk é fechado e teve os servidores
  # invadidos em fevereiro de 2024; o RustDesk é de código aberto.
  if confirmar "Instalar o RustDesk (rustdesk-bin, AUR)?"; then yay -S --needed rustdesk-bin; fi
  if confirmar "Instalar o AnyDesk (anydesk-bin, AUR)?"; then yay -S --needed anydesk-bin; fi
fi

if ! command -v claude >/dev/null 2>&1; then
  info "Claude Code (instalador oficial)"
  curl -fsSL https://claude.ai/install.sh -o /tmp/claude-install.sh
  if confirmar "Rodar o instalador do Claude Code? (abra /tmp/claude-install.sh antes, se quiser ler)"; then
    bash /tmp/claude-install.sh
  fi
  rm -f /tmp/claude-install.sh
else
  info "Claude Code já instalado, pulando"
fi

# 4b) Flatpak, Flathub e loja gráfica (opcional) ------------------------
if [[ "$INSTALAR_FLATPAK" == "s" ]]; then
  info "Flatpak e o repositório Flathub"
  sudo pacman -S --needed --noconfirm flatpak
  sudo flatpak remote-add --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo
  if confirmar "Instalar a loja gráfica GNOME Software (instala apps do Flathub com cliques)?"; then
    sudo pacman -S --needed --noconfirm gnome-software
  fi
fi

# 6) Desenvolvimento -----------------------------------------------------
if [[ "$INSTALAR_DEV" == "s" ]]; then
  info "Ferramentas de desenvolvimento"
  sudo pacman -S --needed --noconfirm \
    github-cli neovim code \
    nodejs npm python python-pip uv go rustup \
    docker docker-compose \
    jq ripgrep fd fzf tmux htop
  rustup default stable || true
  groups "$USER" | grep -q docker || {
    aviso "Docker: entrar no grupo docker dá poder de root. Só faça se precisar."
    if confirmar "Adicionar $USER ao grupo docker?"; then sudo usermod -aG docker "$USER"; fi
  }
fi

# 7) Segurança: defesa ----------------------------------------------------
if [[ "$INSTALAR_SEGURANCA" == "s" ]]; then
  info "Ferramentas de segurança (defesa)"
  sudo pacman -S --needed --noconfirm \
    nftables keepassxc veracrypt wireguard-tools openssh gnupg \
    firejail lynis
  sudo systemctl enable --now nftables

  # 7a) Repositório BlackArch: traz as ferramentas que no Kali vêm prontas
  if ! grep -q '^\[blackarch\]' /etc/pacman.conf; then
    if confirmar "Adicionar o repositório do BlackArch (assinado; instala só a lista abaixo)?"; then
      tmp=$(mktemp -d)
      curl -fsSL https://blackarch.org/strap.sh -o "$tmp/strap.sh"
      # Confira o hash atual em https://blackarch.org/downloads.html antes de rodar
      echo "dc0737cc75d64d03e9ec2212f989f17cdcf0162c2db5980e256093e293abfb8b  $tmp/strap.sh" | sha256sum -c -
      sudo bash "$tmp/strap.sh"   # importa e assina a chave do BlackArch no pacman
      rm -rf "$tmp"
      sudo pacman -Syu --noconfirm
    fi
  else
    info "BlackArch já configurado, pulando"
  fi

  # 7b) Kit de pentest no estilo Kali (lista curada, não o BlackArch inteiro)
  # Use só em redes e sistemas seus ou com autorização por escrito.
  PENTEST=(
    # Recon e OSINT
    whois bind theharvester recon-ng amass subfinder
    # Rede
    nmap masscan openbsd-netcat bettercap responder wireshark-qt tcpdump
    # Web
    burpsuite zaproxy sqlmap nikto gobuster ffuf whatweb wpscan nuclei
    # Senhas e hashes
    john hashcat hydra crunch cewl seclists
    # Wi-Fi
    aircrack-ng hcxtools hcxdumptool reaver wifite
    # Exploração e Active Directory
    metasploit exploitdb python-impacket netexec enum4linux-ng evil-winrm
    # Engenharia reversa e forense
    ghidra radare2 binwalk sleuthkit autopsy volatility3 testdisk foremost
  )
  if confirmar "Instalar o kit de pentest (${#PENTEST[@]} ferramentas)?"; then
    faltando=()
    for pkg in "${PENTEST[@]}"; do
      if pacman -Si "$pkg" >/dev/null 2>&1; then
        sudo pacman -S --needed --noconfirm "$pkg"
      else
        faltando+=("$pkg")
      fi
    done
    groups "$USER" | grep -q wireshark || sudo usermod -aG wireshark "$USER"
    if (( ${#faltando[@]} )); then
      aviso "Não encontrados nos repositórios ativos: ${faltando[*]}"
      aviso "Sem o BlackArch, vários desses não existem. Não instale do AUR para substituir."
    fi
    aviso "Outras ferramentas sob demanda: pacman -Ss nome  /  sudo pacman -S nome"
  fi
fi

# 8) Privacidade de rede (opcional) --------------------------------------
if [[ "$INSTALAR_PRIVACIDADE" == "s" ]]; then
  if confirmar "Ligar MAC aleatório no Wi-Fi e no cabo (NetworkManager)?"; then
    sudo tee /etc/NetworkManager/conf.d/00-mac-aleatorio.conf >/dev/null <<'NM'
[device]
wifi.scan-rand-mac-address=yes

[connection]
wifi.cloned-mac-address=random
ethernet.cloned-mac-address=random
NM
    sudo systemctl restart NetworkManager
  fi
  if confirmar "Desativar o IPv6 no sistema todo?"; then
    sudo tee /etc/sysctl.d/40-ipv6-off.conf >/dev/null <<'SC'
net.ipv6.conf.all.disable_ipv6 = 1
net.ipv6.conf.default.disable_ipv6 = 1
SC
    sudo sysctl --system >/dev/null
  fi
  if confirmar "Instalar o Tor e o torsocks (rodar programas pelo Tor)?"; then
    sudo pacman -S --needed --noconfirm tor torsocks
    sudo systemctl enable --now tor
    aviso "Teste: torsocks curl -s https://check.torproject.org/api/ip"
  fi
fi

# 9) Monitoramento de pacotes e integridade (opcional) --------------------
if [[ "$INSTALAR_MONITORAMENTO" == "s" ]]; then
  info "Monitoramento: arch-audit, rkhunter e avisos na tela"
  sudo pacman -S --needed --noconfirm arch-audit rkhunter libnotify mako

  # 9a) Verificação semanal como root, com relatório em /var/log
  sudo tee /usr/local/bin/verificar-seguranca >/dev/null <<'VS'
#!/usr/bin/env bash
# Relatório semanal: CVEs, arquivos de pacotes alterados, rootkits e pacotes do AUR
LOG=/var/log/verificacao-seguranca.log
{
  echo "===== $(date '+%F %T') ====="
  echo "--- Pacotes com falha conhecida (arch-audit) ---"
  arch-audit || true
  echo "--- Arquivos de pacotes alterados (pacman -Qkk) ---"
  pacman -Qkk 2>&1 | grep -v ' 0 altered files' | grep -iE 'warning|altered|mismatch' || echo "nenhum"
  echo "--- rkhunter (avisos) ---"
  rkhunter --check --sk --rwo --nocolors 2>&1 || true
  echo "--- Pacotes instalados de fora dos repositórios oficiais (AUR) ---"
  pacman -Qm || true
  echo "--- Rastros das campanhas do AUR de 2026 ---"
  grep -rlsE 'atomic-lockfile|js-digest' /home/*/.cache/yay 2>/dev/null || echo "nenhum"
} >> "$LOG" 2>&1
VS
  sudo chmod 755 /usr/local/bin/verificar-seguranca

  sudo tee /etc/systemd/system/verificar-seguranca.service >/dev/null <<'SV'
[Unit]
Description=Verificação semanal de segurança dos pacotes

[Service]
Type=oneshot
ExecStart=/usr/local/bin/verificar-seguranca
SV
  sudo tee /etc/systemd/system/verificar-seguranca.timer >/dev/null <<'TM'
[Unit]
Description=Roda a verificação de segurança toda semana

[Timer]
OnCalendar=weekly
Persistent=true

[Install]
WantedBy=timers.target
TM
  sudo systemctl daemon-reload
  sudo systemctl enable --now verificar-seguranca.timer

  # Linha de base do rkhunter: rode de novo depois de cada atualização grande
  sudo rkhunter --propupd

  # 9b) Aviso diário na tela quando houver correção de segurança para instalar
  mkdir -p "$HOME/.config/systemd/user"
  cat > "$HOME/.config/systemd/user/aviso-arch-audit.service" <<'US'
[Unit]
Description=Avisa quando há pacotes com falha de segurança corrigida

[Service]
Type=oneshot
ExecStart=/usr/bin/bash -c 'r=$(arch-audit -u); [ -n "$r" ] && notify-send -u critical "Atualizações de segurança" "$r" || true'
US
  cat > "$HOME/.config/systemd/user/aviso-arch-audit.timer" <<'UT'
[Unit]
Description=Checa o arch-audit todo dia

[Timer]
OnCalendar=daily
Persistent=true

[Install]
WantedBy=timers.target
UT
  systemctl --user daemon-reload
  systemctl --user enable --now aviso-arch-audit.timer
  aviso "Relatório semanal em /var/log/verificacao-seguranca.log. Para rodar agora: sudo verificar-seguranca"
  aviso "Para o aviso aparecer no Hyprland, adicione 'exec-once = mako' no hyprland.conf"
fi

info "Pronto. Faça logout e login (ou reinicie) para os grupos valerem."
info "Para abrir o Hyprland a partir do terminal: Hyprland"
