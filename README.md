Certificate Management on SMLM and SMLM Proxies
------------------------------------------------

Initial SMLM and Proxy Setup 5.0
--------------------------------
Setup with terraform as usual and then run the script 

- smlm-certificate.sh on the SMLM host 
- smlm-proxy-certificate.sh on all SMLM proxy servers

to replace the CA/CERT/KEY/Intermediate

Run a salt "certs" state on all systems

salt '*' state.apply certs

Renewal SMLM and Proxy Certs 5.0
--------------------------------

In the scripts we have a certificate validaty check / variable that does replace the cert if it is valid for less than one week.
-> this can be adjusted

Run 
- smlm-certificate.sh on the SMLM host
- smlm-proxy-certificate.sh on all SMLM proxy servers

As this does NOT replace the CA - there is no need to do anything on the clients.

This script can be added / enabled to run regularly with the creation of a systemd timer if needed.

ToDo: SMLM 5.1/SMLM Proxy 5.1
-----------------------------
-> here the cerificates are stored differently / in secrets - so we need to enhance / update the scripts after the upgrade to SMLM 5.1
