#!/bin/bash -x

# adjust SMLM config to allow .well-known access via port 80
if ! podman exec -it uyuni-server ls /etc/apache2/conf.d/acme.conf 2>&1 >/dev/null; then
	echo "apache2 needs to be configured for acme"
	cat > /tmp/acme.conf <<- "EOF"
Alias /.well-known /srv/www/htdocs/.well-known
<Directory "/srv/www/htdocs/.well-known">
    SetEnv VIRTUALENV
    Options Indexes SymLinksIfOwnerMatch
    Require all granted
    AllowOverride All
</Directory>
EOF
	podman cp /tmp/acme.conf uyuni-server:/etc/apache2/conf.d/acme.conf
	rm /tmp/acme.conf
	podman exec -it uyuni-server systemctl restart apache2
else
	echo "apache2 already configured for acme"
fi

# install / upgrade acme.sh
curl https://get.acme.sh | sh -s email=$(hostname -f)@suse.com --force --no-cron --install --upgrade

# create / update certificate
SSL_ADDRESS="$(hostname -f):443"
# How long (in seconds) must the currently used certificates be valid at a minimum
# before update is started (604800 is 3600 * 24 * 7 (one week))
MIN_VALID="604800"
if [ "$(echo | openssl s_client -connect $SSL_ADDRESS 2>/dev/null | openssl x509 -noout -checkend $MIN_VALID 2>&1 >/dev/null;echo $?)" == "0" ]; then
	echo "$SSL_ADDRESS certificate is valid for more than $MIN_VALID seconds"
else
	echo "$SSL_ADDRESS certificate is NOT valid for enough time - re-create cert"
        /root/.acme.sh/acme.sh --issue -d $(hostname -f) -w /var/lib/containers/storage/volumes/srv-www/_data/htdocs/ --server letsencrypt --force

	CERTPATH="/root/.acme.sh/$(hostname -f).dev_ecc/"
	CERTIFICATE="$(hostname -f).cer"
	KEY="$(hostname -f).key"
	INTERMEDIATE="ca.cer"
	cp /var/lib/ca-certificates/pem/ISRG_Root_X1.pem $CERTPATH/rootca.cer
	ROOTCA="rootca.cer"

	# replace SMLM certificate
	for FILE in $ROOTCA $INTERMEDIATE $CERTIFICATE $KEY; do
		mgrctl cp $CERTPATH/$FILE server:/tmp
	done
	mgrctl exec -ti -- mgr-ssl-cert-setup --root-ca-file=/tmp/$ROOTCA  --intermediate-ca-file=/tmp/$INTERMEDIATE --server-cert-file=/tmp/$CERTIFICATE --server-key-file=/tmp/$KEY
	mgrctl exec -ti -- rm /tmp/$ROOTCA /tmp/$INTERMEDIATE /tmp/$CERTIFICATE /tmp/$KEY
	mgradm restart
	mgrctl exec mgr-package-rpm-certificate-osimage


	echo "if CA was changed - apply the certs salt state to all clients to update the CA trust"
	echo ""
	echo "salt '*' state.apply certs"
fi
