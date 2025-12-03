#!/bin/bash -x

HOSTNAME=$(cat /etc/HOSTNAME)

# required for acme.sh standalone
if ! which socat 2>&1; then
	transactional-update pkg install socat && reboot
	exit
fi

# install / upgrade acme.sh
curl https://get.acme.sh | sh -s email=$HOSTNAME@suse.com --force --no-cron --install --upgrade

# create / update certificate
SSL_ADDRESS="$HOSTNAME:443"
# How long (in seconds) must the currently used certificates be valid at a minimum
# before update is started (604800 is 3600 * 24 * 7 (one week))
MIN_VALID="604800"
if [ "$(echo | openssl s_client -connect $SSL_ADDRESS 2>/dev/null | openssl x509 -noout -checkend $MIN_VALID 2>&1 >/dev/null;echo $?)" == "0" ]; then
	echo "$SSL_ADDRESS certificate is valid for more than $MIN_VALID seconds"
else
	echo "$SSL_ADDRESS certificate is NOT valid for enough time - re-create cert"
	# need to stop to free up port 80 for standalone acme.sh
	mgrpxy stop
	# generate the cert
	/root/.acme.sh/acme.sh --issue -d $HOSTNAME --standalone --server letsencrypt --force

	CERTPATH="/root/.acme.sh/$HOSTNAME""_ecc"
	CERTIFICATE="$HOSTNAME.cer"
	KEY="$HOSTNAME.key"
	INTERMEDIATE="ca.cer"
	FULLCHAIN="fullchain.cer"
	cp /var/lib/ca-certificates/pem/ISRG_Root_X1.pem $CERTPATH/rootca.cer
	ROOTCA="rootca.cer"

	# replace certs and keys in proxy config

	# ca_crt in /etc/uyuni/proxy/config.yaml ca_crt: "..\n.." <-- single line
	sed -i '/^ca_crt:/,/^[[:alnum:]]/ { /^ca_crt:/d; /^[[:alnum:]]/!d }' /etc/uyuni/proxy/config.yaml
	echo "ca_crt: |" >> /etc/uyuni/proxy/config.yaml
	sed 's/^/    /g' $CERTPATH/$ROOTCA >> /etc/uyuni/proxy/config.yaml

	# server_crt in /etc/uyuni/proxy/httpd.yaml     server_crt: "..\n.." <-- single line
	sed -i '/^    server_crt:/,/^[[:alnum:]]/ { /^    server_crt:/d; /^[[:alnum:]]/!d }' /etc/uyuni/proxy/httpd.yaml
	echo "    server_crt: |" >> /etc/uyuni/proxy/httpd.yaml
	sed 's/^/        /g' $CERTPATH/$FULLCHAIN >> /etc/uyuni/proxy/httpd.yaml

	# server_key in /etc/uyuni/proxy/httpd.yaml     server_key: | <-- default with cr/lf but with intention
	sed -i '/^    server_key:/,/^[[:alnum:]]/ { /^    server_key:/d; /^[[:alnum:]]/!d }' /etc/uyuni/proxy/httpd.yaml
	echo "    server_key: |" >> /etc/uyuni/proxy/httpd.yaml
	sed 's/^/        /g' $CERTPATH/$KEY >> /etc/uyuni/proxy/httpd.yaml

	# start proxy again
	mgrpxy start
fi

