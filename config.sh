#!/bin/bash
# Configura o Arch no pendrive. Rodar no live, DEPOIS do pacstrap, com o pendrive montado em /mnt.
set -e
mountpoint -q /mnt || { echo "ERRO: /mnt nao esta montado"; exit 1; }
[ -x /mnt/bin/bash ] || { echo "ERRO: pacstrap nao terminou (/mnt/bin/bash nao existe)"; exit 1; }

read -rp "Nome do seu usuario [andre]: " USR </dev/tty; USR=${USR:-andre}

echo ">> fstab"
genfstab -U /mnt > /mnt/etc/fstab

echo ">> configurando dentro do sistema"
arch-chroot /mnt /bin/bash -e <<CHROOT
ln -sf /usr/share/zoneinfo/America/Sao_Paulo /etc/localtime
hwclock --systohc
sed -i 's/^#pt_BR.UTF-8/pt_BR.UTF-8/;s/^#en_US.UTF-8/en_US.UTF-8/' /etc/locale.gen
locale-gen
echo "LANG=pt_BR.UTF-8" > /etc/locale.conf
echo "KEYMAP=br-abnt2" > /etc/vconsole.conf
echo "archusb" > /etc/hostname
id -u $USR >/dev/null 2>&1 || useradd -m -G wheel $USR
echo "%wheel ALL=(ALL:ALL) ALL" > /etc/sudoers.d/10-wheel
chmod 440 /etc/sudoers.d/10-wheel
# rede: placas antigas (forcedeth com MSI desligado) e internet ligando sozinha
echo "options forcedeth msi=0 msix=0" > /etc/modprobe.d/forcedeth.conf
pacman -S --noconfirm --needed linux-headers broadcom-wl-dkms || true
systemctl enable NetworkManager
CHROOT

echo ">> senha do root"
arch-chroot /mnt passwd </dev/tty
echo ">> senha do $USR"
arch-chroot /mnt passwd "$USR" </dev/tty

echo
echo "PRONTO. Manda isso pro Claude:"
lsblk -f
