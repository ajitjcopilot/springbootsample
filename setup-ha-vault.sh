#!/bin/bash
set -e

# Create necessary directories
echo "Creating directories..."
mkdir -p vault/{config,certs,data,audit,file}
mkdir -p consul/{config,data}
chmod -R 777 vault/ consul/

# Generate SSL certificates if they don't exist
if [ ! -f "vault/certs/server.crt" ] || [ ! -f "vault/certs/server.key" ]; then
    echo "Generating SSL certificates..."
    openssl req -x509 -nodes -days 3650 -newkey rsa:4096 \
        -keyout vault/certs/server.key \
        -out vault/certs/server.crt \
        -subj "/C=US/ST=CA/L=SanFrancisco/O=MyOrg/CN=vault"
    cp vault/certs/server.crt vault/certs/ca.crt
fi

# Create Consul configuration
cat > consul/config/consul.hcl <<EOL
datacenter = "dc1"
data_dir = "/consul/data"
client_addr = "0.0.0.0"
ui_config {
  enabled = true
}
server = true
bootstrap_expect = 1
acl = {
  enabled = true
  default_policy = "deny"
  enable_token_persistence = true
}
EOL

# Create Vault HA configuration
cp vault-ha-config.hcl vault/config/vault.hcl

# Create docker-compose file for HA setup
cat > docker-compose-ha.yml <<EOL
version: '3.8'

services:
  # Consul for service discovery
  consul:
    image: hashicorp/consul:1.15
    container_name: consul
    command: agent -config-dir=/consul/config
    volumes:
      - ./consul/config:/consul/config
      - consul_data:/consul/data
    ports:
      - "8500:8500"
    networks:
      - vault
    restart: unless-stopped

  # Vault Server 1
  vault-1:
    image: hashicorp/vault:1.15
    container_name: vault-1
    environment:
      - VAULT_ADDR=https://127.0.0.1:8200
      - VAULT_API_ADDR=https://vault-1:8200
      - VAULT_CLUSTER_ADDR=https://vault-1:8201
    ports:
      - "8200:8200"
    volumes:
      - ./vault/config:/vault/config
      - ./vault/certs:/vault/config/certs
      - ./vault/audit:/vault/audit
      - ./vault/file:/vault/file
      - ./vault/data:/vault/data
    cap_add:
      - IPC_LOCK
    entrypoint: vault server -config=/vault/config/vault.hcl
    networks:
      - vault
    depends_on:
      - consul
    restart: unless-stopped

  # Vault Server 2
  vault-2:
    image: hashicorp/vault:1.15
    container_name: vault-2
    environment:
      - VAULT_ADDR=https://127.0.0.1:8200
      - VAULT_API_ADDR=https://vault-2:8200
      - VAULT_CLUSTER_ADDR=https://vault-2:8201
    volumes:
      - ./vault/config:/vault/config
      - ./vault/certs:/vault/config/certs
      - ./vault/audit:/vault/audit
      - ./vault/file:/vault/file
      - ./vault/data:/vault/data
    cap_add:
      - IPC_LOCK
    entrypoint: vault server -config=/vault/config/vault.hcl
    networks:
      - vault
    depends_on:
      - consul
      - vault-1
    restart: unless-stopped

  # Vault Server 3
  vault-3:
    image: hashicorp/vault:1.15
    container_name: vault-3
    environment:
      - VAULT_ADDR=https://127.0.0.1:8200
      - VAULT_API_ADDR=https://vault-3:8200
      - VAULT_CLUSTER_ADDR=https://vault-3:8201
    volumes:
      - ./vault/config:/vault/config
      - ./vault/certs:/vault/config/certs
      - ./vault/audit:/vault/audit
      - ./vault/file:/vault/file
      - ./vault/data:/vault/data
    cap_add:
      - IPC_LOCK
    entrypoint: vault server -config=/vault/config/vault.hcl
    networks:
      - vault
    depends_on:
      - consul
      - vault-1
      - vault-2
    restart: unless-stopped

  # Vault UI
  vault-ui:
    image: djenriquez/vault-ui:latest
    environment:
      - VAULT_URL_DEFAULT=https://vault-1:8200
      - NODE_TLS_REJECT_UNAUTHORIZED=0
    ports:
      - "8000:80"
    networks:
      - vault
    depends_on:
      - vault-1
      - vault-2
      - vault-3
    restart: unless-stopped

networks:
  vault:
    driver: bridge

volumes:
  consul_data:
EOL

echo "HA Vault setup complete!"
echo "To start the HA Vault cluster, run:"
echo "  docker-compose -f docker-compose-ha.yml up -d"
echo ""
echo "After starting, you'll need to initialize and unseal each Vault instance."
echo "Use the same unseal keys for all instances."
