#!/usr/bin/env bash
# Prepara um servidor Ubuntu 24.04 novo para o Z-Barber. Rodar UMA vez, como root:
#   bash preparar.sh
# Depois disso, o acesso é só pelo usuário "zebarber" com chave SSH.
set -euo pipefail

USUARIO=zebarber
PASTA=/opt/zebarber
REPO=https://github.com/LorenaAssis/Z-Barber.git

if [[ $EUID -ne 0 ]]; then echo "Rode como root."; exit 1; fi
if [[ ! -s /root/.ssh/authorized_keys ]]; then
  echo "Nenhuma chave SSH em /root/.ssh/authorized_keys. Crie o servidor com chave SSH antes de rodar."; exit 1
fi

echo "== 1. Atualizações do sistema, inclusive automáticas de segurança"
export DEBIAN_FRONTEND=noninteractive
apt-get update -q
apt-get upgrade -yq
apt-get install -yq ca-certificates curl git ufw fail2ban unattended-upgrades
dpkg-reconfigure -f noninteractive unattended-upgrades

echo "== 2. Firewall: só SSH entra. O n8n não abre porta; o tráfego chega pelo túnel da Cloudflare"
ufw default deny incoming
ufw default allow outgoing
ufw allow OpenSSH
ufw --force enable

echo "== 3. SSH só com chave, sem senha e sem login direto de root"
cat > /etc/ssh/sshd_config.d/zebarber.conf <<'EOF'
PasswordAuthentication no
KbdInteractiveAuthentication no
PermitRootLogin no
EOF
systemctl enable --now fail2ban

echo "== 4. Docker (repositório oficial)"
install -m 0755 -d /etc/apt/keyrings
curl -fsSL https://download.docker.com/linux/ubuntu/gpg -o /etc/apt/keyrings/docker.asc
chmod a+r /etc/apt/keyrings/docker.asc
. /etc/os-release
echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/ubuntu ${VERSION_CODENAME} stable" \
  > /etc/apt/sources.list.d/docker.list
apt-get update -q
apt-get install -yq docker-ce docker-ce-cli containerd.io docker-compose-plugin

echo "== 5. Usuário $USUARIO (mesmas chaves SSH do root, pode usar o Docker)"
id "$USUARIO" &>/dev/null || adduser --disabled-password --gecos "" "$USUARIO"
usermod -aG docker,sudo "$USUARIO"
echo "$USUARIO ALL=(ALL) NOPASSWD:ALL" > /etc/sudoers.d/$USUARIO
install -d -m 700 -o "$USUARIO" -g "$USUARIO" /home/$USUARIO/.ssh
install -m 600 -o "$USUARIO" -g "$USUARIO" /root/.ssh/authorized_keys /home/$USUARIO/.ssh/authorized_keys

echo "== 6. Código do projeto em $PASTA"
if [[ ! -d $PASTA/.git ]]; then git clone "$REPO" "$PASTA"; fi
chown -R "$USUARIO:$USUARIO" "$PASTA"
install -d -m 700 -o "$USUARIO" -g "$USUARIO" "$PASTA/backups"

echo "== 7. Backup diário às 3h (workflows e credenciais criptografadas, guarda 14 dias)"
cat > /etc/cron.d/zebarber-backup <<EOF
0 3 * * * $USUARIO $PASTA/scripts/servidor/backup.sh >> $PASTA/backups/backup.log 2>&1
EOF

systemctl restart ssh
echo
echo "Pronto. Próximos passos (docs/servidor.md):"
echo "  1. Entrar como $USUARIO:  ssh $USUARIO@<ip-do-servidor>"
echo "  2. Criar $PASTA/.env a partir do .env.example"
echo "  3. Subir:  cd $PASTA && docker compose -f docker-compose.yml -f docker-compose.servidor.yml --profile named up -d"
