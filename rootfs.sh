#!/bin/sh
# Imagen Arch Linux ARM para flashear en userdata (correr como root en aarch64)
set -eu
ROOT=$(cd "$(dirname "$0")" && pwd)
W=$ROOT/work/rootfs
R=$W/root
OUT=$ROOT/out
URL=http://os.archlinuxarm.org/os/ArchLinuxARM-aarch64-latest.tar.gz

apt-get install -y --no-install-recommends libarchive-tools android-sdk-libsparse-utils
mkdir -p "$R" "$OUT"
curl -fL --retry 3 -o "$W/ArchLinuxARM-aarch64-latest.tar.gz" "$URL"
curl -fL --retry 3 -o "$W/md5" "$URL.md5"
(cd "$W" && md5sum -c md5)
bsdtar -xpf "$W/ArchLinuxARM-aarch64-latest.tar.gz" -C "$R"

# El kernel de Arch no se usa (arrancamos el nuestro)
rm -rf "$R"/boot/* "$R"/usr/lib/modules/* "$R"/usr/lib/firmware/*
echo g32 >"$R/etc/hostname"

# Red por USB: el telefono es 172.16.42.1 y le da IP a la PC
cat >"$R/etc/systemd/network/10-usb0.network" <<'N'
[Match]
Name=usb0

[Network]
Address=172.16.42.1/24
DHCPServer=yes

[DHCPServer]
EmitRouter=no
EmitDNS=no
N

# Agrandar el sistema a todo userdata
cat >"$R/etc/systemd/system/agrandar.service" <<'S'
[Unit]
Description=Agrandar la raiz a todo userdata

[Service]
Type=oneshot
ExecStart=/usr/bin/resize2fs /dev/disk/by-label/archroot

[Install]
WantedBy=multi-user.target
S
W1=$R/etc/systemd/system/multi-user.target.wants
W2=$R/etc/systemd/system/getty.target.wants
mkdir -p "$W1" "$W2"
ln -sf /etc/systemd/system/agrandar.service "$W1/agrandar.service"
ln -sf /usr/lib/systemd/system/systemd-networkd.service "$W1/systemd-networkd.service"
ln -sf /usr/lib/systemd/system/sshd.service "$W1/sshd.service"
ln -sf /usr/lib/systemd/system/serial-getty@.service "$W2/serial-getty@ttyGS0.service"

truncate -s 4G "$W/arch.ext4"
mkfs.ext4 -q -F -L archroot -d "$R" "$W/arch.ext4"
img2simg "$W/arch.ext4" "$OUT/arch-userdata.img"
chmod 644 "$OUT/arch-userdata.img"
ls -lh "$OUT"
