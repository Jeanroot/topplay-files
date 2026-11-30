#!/bin/bash

IP_VPS=$(curl -4 -s ifconfig.me)

echo "=========================================================="
echo " INICIANDO INSTALAÇÃO AUTOMÁTICA TV PLAY PRO (V 11.5)     "
echo "=========================================================="

echo "[1/8] A instalar o Servidor Web, Banco de Dados, PHP, DNS e ferramentas de Firewall..."
apt-get update -y
apt-get install -y apache2 mariadb-server php libapache2-mod-php php-mysql php-curl curl dnsmasq unzip ufw iptables-persistent netfilter-persistent ipset

echo "[2/8] A configurar IPs do Brasil (IPSet) para proteção DNS..."
ipset create brasil_ips hash:net >/dev/null 2>&1 || true
ipset flush brasil_ips
curl -s https://www.ipdeny.com/ipblocks/data/countries/br.zone | while read ip; do ipset add brasil_ips $ip; done

echo "[3/8] A configurar Firewall UFW..."
ufw --force reset
ufw default deny incoming
ufw default allow outgoing
ufw allow 22/tcp
ufw allow 80/tcp
ufw allow 443/tcp
ufw route allow proto udp from any to any port 53
ufw route allow proto tcp from any to any port 53
iptables -I INPUT -p udp --dport 53 -m set ! --match-set brasil_ips src -j DROP
iptables -I INPUT -p tcp --dport 53 -m set ! --match-set brasil_ips src -j DROP
netfilter-persistent save
ufw --force enable

echo "[4/8] A configurar o Servidor DNS (Dnsmasq) seguro..."
systemctl disable systemd-resolved > /dev/null 2>&1
systemctl stop systemd-resolved > /dev/null 2>&1
rm -f /etc/resolv.conf
echo "nameserver 8.8.8.8" > /etc/resolv.conf

cat << DNS_EOF > /etc/dnsmasq.conf
listen-address=0.0.0.0
port=53
bind-interfaces
user=dnsmasq
group=nogroup
cache-size=1000
no-resolv
local-service
server=8.8.8.8
server=1.1.1.1
address=/app.redbull.tv/$IP_VPS
address=/rb-tv.akamaized.net/$IP_VPS
address=/redbull.tv/$IP_VPS
address=/app.ss-iptv.com/$IP_VPS
address=/ss-iptv.com/$IP_VPS
address=/app.aljazeera.com/$IP_VPS
address=/smart-stb.net/$IP_VPS
address=/smart-stb.tv/$IP_VPS
address=/api.smart-stb.net/$IP_VPS
address=/yupptv.com/$IP_VPS
address=/app.yupptv.com/$IP_VPS
address=/smartup.tv/$IP_VPS
address=/app.smartup.tv/$IP_VPS
address=/tv.smartup.tv/$IP_VPS
address=/iptvportal.ru/$IP_VPS
address=/go.iptvportal.ru/$IP_VPS
address=/app.iptvportal.ru/$IP_VPS
DNS_EOF

systemctl restart dnsmasq
systemctl enable dnsmasq

echo "[5/8] A configurar a Base de Dados..."
systemctl start mariadb
systemctl enable mariadb

mysql -e "CREATE DATABASE IF NOT EXISTS painel_iptv CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;"
mysql -e "CREATE USER IF NOT EXISTS 'iptv_user'@'localhost' IDENTIFIED BY 'iptv12345';"
mysql -e "GRANT ALL PRIVILEGES ON painel_iptv.* TO 'iptv_user'@'localhost';"
mysql -e "FLUSH PRIVILEGES;"

mysql -e "USE painel_iptv;
CREATE TABLE IF NOT EXISTS admin (id INT AUTO_INCREMENT PRIMARY KEY, login VARCHAR(50), senha VARCHAR(50), tipo VARCHAR(20) DEFAULT 'admin', creditos INT DEFAULT 0, id_master INT DEFAULT 0);
INSERT IGNORE INTO admin (id, login, senha, tipo) VALUES (1, 'admin', 'admin', 'admin');
CREATE TABLE IF NOT EXISTS clientes (id INT AUTO_INCREMENT PRIMARY KEY, nome VARCHAR(100), mac_address VARCHAR(20), lista_m3u TEXT, tipo VARCHAR(20), vencimento DATETIME, status VARCHAR(20) DEFAULT 'ativo', id_revendedor INT DEFAULT 1);
CREATE TABLE IF NOT EXISTS configuracoes (id INT PRIMARY KEY, app_nome VARCHAR(255), app_logo VARCHAR(255), dns_url VARCHAR(255), whatsapp VARCHAR(50), email VARCHAR(100));
INSERT IGNORE INTO configuracoes (id, app_nome, app_logo, dns_url, whatsapp, email) VALUES (1, 'TOP IPTV PRO', '', 'http://tvsbr.top/app', '', '');"

if [ -n "https://github.com/Jeanroot/topplay-files/releases/download/v11.5/TopPlay.sql" ]; then
    curl -L -s "__TOPPLAY_SQL_URL__" -o /tmp/TopPlay.sql
    if [ -s "/tmp/TopPlay.sql" ]; then
        mysql painel_iptv < /tmp/TopPlay.sql 2>/dev/null || true
    fi
    rm -f /tmp/TopPlay.sql
fi

echo "[6/8] A preparar os diretórios..."
rm -f /var/www/html/index.html
mkdir -p /var/www/html/painel
mkdir -p /var/www/html/app

echo "[7/8] A descarregar e extrair os ficheiros..."
curl -L -s "https://github.com/Jeanroot/topplay-files/releases/download/v11.5/TopPlay.zip" -o /tmp/TopPlay.zip
unzip -o /tmp/TopPlay.zip -d /var/www/html/
rm -f /tmp/TopPlay.zip

echo "[8/8] A forçar o redirecionamento Isolado (Anti-Mistura) e reiniciar..."
cat << 'EOF_CONF' > /etc/apache2/sites-available/000-default.conf
<VirtualHost *:80>
    ServerAdmin webmaster@localhost
    DocumentRoot /var/www/html
    ErrorDocument 404 /index.php
    <Directory /var/www/html>
        Options Indexes FollowSymLinks
        AllowOverride All
        Require all granted
        
        RewriteEngine On
        
        RewriteCond %{REQUEST_FILENAME} -d [OR]
        RewriteCond %{REQUEST_FILENAME} -f
        RewriteRule ^ - [L]
        
        RewriteCond %{REQUEST_URI} ^/Android/ [NC]
        RewriteRule ^(.*)$ /Android/index.php [L,QSA]
        
        RewriteRule ^(.*)$ /index.php [L,QSA]
    </Directory>
</VirtualHost>
EOF_CONF

a2enmod rewrite > /dev/null 2>&1
chown -R www-data:www-data /var/www/html/
chmod -R 755 /var/www/html/
systemctl restart apache2

echo "=========================================================="
echo " ✅ INSTALAÇÃO DA TV PLAY PRO CONCLUÍDA COM SUCESSO!      "
echo "=========================================================="
echo "🔗 Aceda ao Player de TV (Smart) em: http://$IP_VPS"
echo "🔗 Aceda ao Player Android em: http://$IP_VPS/Android/"
echo "🔗 Aceda ao Painel Admin em: http://$IP_VPS/painel (Utilizador: admin / Senha: admin)"
echo "🔗 Aceda ao Site de Cadastro em: http://$IP_VPS/app"
echo "=========================================================="
