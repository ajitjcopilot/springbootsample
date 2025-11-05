#!/bin/bash

# Check if Vault is running
check_vault_status() {
    if ! curl -s -k https://localhost:8200/v1/sys/health | grep -q "sealed"; then
        echo "Vault is not running or not properly initialized."
        exit 1
    fi
}

# Initialize Vault
initialize_vault() {
    echo "Initializing Vault..."
    INIT_OUTPUT=$(docker-compose exec -T vault vault operator init -key-shares=5 -key-threshold=3 -format=json)
    
    # Save the output to a file
    echo "$INIT_OUTPUT" > vault-init.json
    
    # Extract and display the unseal keys and root token
    echo "Vault initialized successfully!"
    echo "Unseal keys and root token have been saved to vault-init.json"
    echo "Make sure to keep this file secure!"
    
    # Display the unseal keys and root token
    echo -e "\nUnseal Keys (save these in a secure location):"
    jq -r '.unseal_keys_b64[]' vault-init.json
    echo -e "\nRoot Token (save this in a secure location):"
    jq -r '.root_token' vault-init.json
}

# Unseal Vault
unseal_vault() {
    if [ ! -f "vault-init.json" ]; then
        echo "Error: vault-init.json not found. Please initialize Vault first."
        exit 1
    fi
    
    echo "Unsealing Vault..."
    
    # Use the first 3 keys to unseal
    for i in {0..2}; do
        KEY=$(jq -r ".unseal_keys_b64[$i]" vault-init.json)
        if [ "$KEY" != "null" ]; then
            echo "Using key $(($i+1)) of 3 to unseal..."
            docker-compose exec -T vault vault operator unseal $KEY
        fi
    done
    
    echo "Vault unsealed successfully!"
}

# Enable Vault UI
enable_vault_ui() {
    echo "Enabling Vault UI..."
    docker-compose exec -T vault vault secrets enable -path=secret kv-v2
    echo "Vault UI enabled at https://localhost:8200"
}

# Store application secrets in Vault
store_secrets() {
    if [ -z "$1" ] || [ -z "$2" ]; then
        echo "Usage: $0 store-secrets <role_id> <secret_id>"
        exit 1
    fi
    
    ROLE_ID=$1
    SECRET_ID=$2
    
    # Login with AppRole
    echo "Logging in with AppRole..."
    LOGIN_RESPONSE=$(curl -s -k --request POST \
        --data "{\"role_id\":\"$ROLE_ID\",\"secret_id\":\"$SECRET_ID\"}" \
        https://localhost:8200/v1/auth/approle/login)
        
    CLIENT_TOKEN=$(echo $LOGIN_RESPONSE | jq -r '.auth.client_token')
    
    if [ -z "$CLIENT_TOKEN" ] || [ "$CLIENT_TOKEN" = "null" ]; then
        echo "Failed to authenticate with AppRole"
        exit 1
    fi
    
    # Store secrets
    echo "Storing application secrets in Vault..."
    
    # Generate random passwords if not set
    MONGO_PASSWORD=${MONGO_PASSWORD:-$(openssl rand -base64 16)}
    REDIS_PASSWORD=${REDIS_PASSWORD:-$(openssl rand -base64 16)}
    RABBITMQ_PASSWORD=${RABBITMQ_PASSWORD:-$(openssl rand -base64 16)}
    
    # Store MongoDB secret
    curl -s -k --header "X-Vault-Token: $CLIENT_TOKEN" \
        --request POST \
        --data "{\"data\":{\"spring.data.mongodb.uri\":\"mongodb://spring:${MONGO_PASSWORD}@mongodb:27017/sampledb?authSource=admin\"}}" \
        https://localhost:8200/v1/secret/data/spring-boot/application > /dev/null
    
    # Store Redis secret
    curl -s -k --header "X-Vault-Token: $CLIENT_TOKEN" \
        --request POST \
        --data "{\"data\":{\"spring.redis.password\":\"${REDIS_PASSWORD}\"}}" \
        https://localhost:8200/v1/secret/data/spring-boot/application > /dev/null
    
    # Store RabbitMQ secret
    curl -s -k --header "X-Vault-Token: $CLIENT_TOKEN" \
        --request POST \
        --data "{\"data\":{\"spring.rabbitmq.password\":\"${RABBITMQ_PASSWORD}\"}}" \
        https://localhost:8200/v1/secret/data/spring-boot/application > /dev/null
    
    # Store other configuration
    curl -s -k --header "X-Vault-Token: $CLIENT_TOKEN" \
        --request POST \
        --data '{"data":{
            "management.endpoints.web.exposure.include":"health,info,metrics,prometheus",
            "management.endpoint.metrics.enabled":"true",
            "management.metrics.export.prometheus.enabled":"true",
            "management.tracing.sampling.probability":"1.0",
            "otel.exporter.otlp.endpoint":"http://otel-collector:4317",
            "otel.service.name":"spring-boot-sample"
        }}' \
        https://localhost:8200/v1/secret/data/spring-boot/application > /dev/null
    
    echo "Secrets stored successfully in Vault!"
}

# Create AppRole
create_approle() {
    if [ -z "$1" ] || [ -z "$2" ]; then
        echo "Usage: $0 create-approle <role_name> <policy_name>"
        exit 1
    fi
    
    ROLE_NAME=$1
    POLICY_NAME=$2
    
    # Create policy
    echo "Creating policy '$POLICY_NAME'..."
    docker-compose exec -T vault vault policy write $POLICY_NAME - <<EOF
path "secret/data/spring-boot/*" {
  capabilities = ["read"]
}
EOF
    
    # Create AppRole
    echo "Creating AppRole '$ROLE_NAME'..."
    ROLE_ID=$(docker-compose exec -T vault vault write -field=role_id auth/approle/role/$ROLE_NAME \
        secret_id_ttl=0 \
        token_num_uses=0 \
        token_ttl=20m \
        token_max_ttl=30m \
        secret_id_num_uses=0 \
        token_policies=$POLICY_NAME | tr -d '\r')
    
    # Get Secret ID
    SECRET_ID=$(docker-compose exec -T vault vault write -f -field=secret_id auth/approle/role/$ROLE_NAME/secret-id | tr -d '\r')
    
    echo -e "\nAppRole created successfully!"
    echo "Role ID: $ROLE_ID"
    echo "Secret ID: $SECRET_ID"
    echo -e "\nAdd these to your .env file:"
    echo "VAULT_ROLE_ID=$ROLE_ID"
    echo "VAULT_SECRET_ID=$SECRET_ID"
}

# Main menu
case "$1" in
    init)
        initialize_vault
        ;;
    unseal)
        unseal_vault
        ;;
    enable-ui)
        enable_vault_ui
        ;;
    store-secrets)
        store_secrets "$2" "$3"
        ;;
    create-approle)
        create_approle "$2" "$3"
        ;;
    *)
        echo "Usage: $0 {init|unseal|enable-ui|store-secrets <role_id> <secret_id>|create-approle <role_name> <policy_name>}"
        exit 1
        ;;
esac
