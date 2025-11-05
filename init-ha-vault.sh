#!/bin/bash
set -e

# Check if Vault is running
check_vault() {
    if ! curl -s -k https://localhost:8200/v1/sys/health | grep -q "sealed"; then
        echo "Vault is not running or not properly initialized."
        exit 1
    fi
}

# Initialize the first Vault node
initialize_vault() {
    echo "Initializing Vault cluster..."
    INIT_OUTPUT=$(docker-compose -f docker-compose-ha.yml exec -T vault-1 vault operator init \
        -key-shares=5 \
        -key-threshold=3 \
        -format=json)
    
    # Save the output to a file
    echo "$INIT_OUTPUT" > vault-ha-init.json
    
    # Extract the unseal keys and root token
    UNSEAL_KEYS=$(echo $INIT_OUTPUT | jq -r '.unseal_keys_b64[]')
    ROOT_TOKEN=$(echo $INIT_OUTPUT | jq -r '.root_token')
    
    echo "Vault cluster initialized successfully!"
    echo "Unseal keys and root token have been saved to vault-ha-init.json"
    echo -e "\nRoot Token: $ROOT_TOKEN"
    echo -e "\nUnseal Keys (save these in a secure location):"
    echo "$UNSEAL_KEYS"
}

# Unseal all Vault nodes
unseal_vault() {
    if [ ! -f "vault-ha-init.json" ]; then
        echo "Error: vault-ha-init.json not found. Please initialize Vault first."
        exit 1
    fi
    
    # Get unseal keys from the initialization file
    UNSEAL_KEYS=($(jq -r '.unseal_keys_b64[]' vault-ha-init.json))
    
    echo "Unsealing Vault nodes..."
    
    # Unseal each Vault node with 3 keys (quorum)
    for i in {1..3}; do
        echo -e "\nUnsealing vault-$i..."
        for j in {0..2}; do  # Use first 3 keys for quorum
            KEY="${UNSEAL_KEYS[$j]}"
            if [ ! -z "$KEY" ]; then
                echo "Using key $(($j+1)) to unseal vault-$i..."
                docker-compose -f docker-compose-ha.yml exec -T vault-$i vault operator unseal $KEY
            fi
        done
    done
    
    echo -e "\nVault cluster unsealed successfully!"
}

# Enable audit logging
enable_audit_logging() {
    echo "Enabling audit logging..."
    
    # Login with root token
    ROOT_TOKEN=$(jq -r '.root_token' vault-ha-init.json)
    export VAULT_TOKEN=$ROOT_TOKEN
    export VAULT_ADDR=https://localhost:8200
    
    # Enable file audit device
    docker-compose -f docker-compose-ha.yml exec -T vault-1 vault login $ROOT_TOKEN
    docker-compose -f docker-compose-ha.yml exec -T vault-1 vault audit enable file file_path=/vault/audit/audit.log
    
    echo "Audit logging enabled. Logs are being written to /vault/audit/audit.log"
}

# Configure Vault for production
configure_vault() {
    echo "Configuring Vault for production..."
    
    # Login with root token
    ROOT_TOKEN=$(jq -r '.root_token' vault-ha-init.json)
    export VAULT_TOKEN=$ROOT_TOKEN
    export VAULT_ADDR=https://localhost:8200
    
    # Enable KV v2 secrets engine
    docker-compose -f docker-compose-ha.yml exec -T vault-1 vault secrets enable -version=2 -path=secret kv
    
    # Enable AppRole auth method
    docker-compose -f docker-compose-ha.yml exec -T vault-1 vault auth enable approle
    
    # Create a policy for the Spring Boot application
    docker-compose -f docker-compose-ha.yml exec -T vault-1 vault policy write spring-boot-policy - <<EOF
path "secret/data/spring-boot/*" {
  capabilities = ["read"]
}

path "database/creds/mongodb" {
  capabilities = ["read"]
}

path "rabbitmq/creds/rabbitmq" {
  capabilities = ["read"]
}
EOF

    # Create AppRole for the Spring Boot application
    ROLE_ID=$(docker-compose -f docker-compose-ha.yml exec -T vault-1 vault write -field=role_id auth/approle/role/spring-boot-role \
        secret_id_ttl=0 \
        token_num_uses=0 \
        token_ttl=20m \
        token_max_ttl=30m \
        secret_id_num_uses=0 \
        token_policies=spring-boot-policy | tr -d '\r')
    
    # Get Secret ID
    SECRET_ID=$(docker-compose -f docker-compose-ha.yml exec -T vault-1 vault write -f -field=secret_id auth/approle/role/spring-boot-role/secret-id | tr -d '\r')
    
    # Enable database secrets engine
    docker-compose -f docker-compose-ha.yml exec -T vault-1 vault secrets enable database
    
    # Configure MongoDB database connection
    docker-compose -f docker-compose-ha.yml exec -T vault-1 vault write database/config/mongodb \
        plugin_name=mongodb-database-plugin \
        allowed_roles="mongodb" \
        connection_url="mongodb://{{username}}:{{password}}@mongodb:27017/admin" \
        username="admin" \
        password="${MONGO_PASSWORD}"
    
    # Create MongoDB role
    docker-compose -f docker-compose-ha.yml exec -T vault-1 vault write database/roles/mongodb \
        db_name=mongodb \
        creation_statements='{ "db": "admin", "roles": [{ "role": "readWrite" }, {"role": "read", "db": "sampledb"}] }' \
        default_ttl="1h" \
        max_ttl="24h"
    
    # Enable RabbitMQ secrets engine
    docker-compose -f docker-compose-ha.yml exec -T vault-1 vault secrets enable rabbitmq
    
    # Configure RabbitMQ connection
    docker-compose -f docker-compose-ha.yml exec -T vault-1 vault write rabbitmq/config/connection \
        connection_uri="http://rabbitmq:15672" \
        username="guest" \
        password="guest"
    
    # Create RabbitMQ role
    docker-compose -f docker-compose-ha.yml exec -T vault-1 vault write rabbitmq/roles/rabbitmq \
        vhosts='{"/":{"configure":"^$", "write":".*", "read":".*"}}' \
        tags="administrator"
    
    echo -e "\nVault configuration complete!"
    echo -e "\nAdd these to your .env file:"
    echo "VAULT_ROLE_ID=$ROLE_ID"
    echo "VAULT_SECRET_ID=$SECRET_ID"
}

# Main menu
case "$1" in
    init)
        check_vault
        initialize_vault
        ;;
    unseal)
        unseal_vault
        ;;
    audit)
        enable_audit_logging
        ;;
    configure)
        configure_vault
        ;;
    *)
        echo "Usage: $0 {init|unseal|audit|configure}"
        exit 1
        ;;
esac
