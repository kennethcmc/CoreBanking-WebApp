# 1. Combine the site cert and the intermediate CA
cat wildcard_generalbank_ca-2026.crt DigiCertCA.crt > fullchain.crt
# 2. Upload the Full Chain to Key Vault
az keyvault secret set --vault-name kv-cb-dev --name kafka-proxy-cert --file fullchain.crt
# 3. Upload the Private Key to Key Vault
az keyvault secret set --vault-name kv-cb-dev --name kafka-proxy-key --file wildcard_generalbank_ca-2026.key
