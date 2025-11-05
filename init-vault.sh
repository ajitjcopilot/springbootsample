#!/bin/bash
set -e

# Wait for Vault to be ready
sleep 5

# Initialize Vault
echo "Initializing Vault..."
INIT_OUTPUT=$(docker-compose exec -T vault vault operator init -key-shares=5 -key-threshold=3 -format=json)

# Extract unseal keys and root token
UNSEAL_KEYS=$(echo $INIT_OUTPUT | jq -r '.unseal_keys_b64[]')
ROOT_TOKEN=$(echo $INIT_OUTPUT | jq -r '.root_token')

# Unseal Vault
echo "Unsealing Vault..."
for key in $UNSEAL_KEYS; do
    if [ $i -lt 3 ]; then  # We need 3 out of 5 keys to unseal
        docker-compose exec -T vault vault operator unseal $key
    fi
    ((i=i+1))
done

# Login with root token
docker-compose exec -T vault vault login $ROOT_TOKEN

# Enable Key-Value secrets engine
docker-compose exec -T vault vault secrets enable -version=2 -path=secret kv

# Enable AppRole authentication
docker-compose exec -T vault vault auth enable approle

# Create a policy for our application
docker-compose exec -T vault vault policy write spring-boot-policy - <<EOF
path "secret/data/spring-boot/*" {
  capabilities = ["read"]
}
EOF

# Create AppRole for Spring Boot application
ROLE_ID=$(docker-compose exec -T vault vault write -field=role_id auth/approle/role/spring-boot-role \
    secret_id_ttl=0 \
    token_num_uses=0 \
    token_ttl=20m \
    token_max_ttl=30m \
    secret_id_num_uses=0 \
    token_policies=spring-boot-policy | tr -d '\r')

# Get Secret ID
SECRET_ID=$(docker-compose exec -T vault vault write -f -field=secret_id auth/approle/role/spring-boot-role/secret-id | tr -d '\r')

# Store secrets in Vault
echo "Storing secrets in Vault..."
docker-compose exec -T vault vault kv put secret/spring-boot/application \
  spring.security.user.password=@/vault/config/secrets/spring-security-password \
  spring.data.mongodb.uri=@/vault/config/secrets/mongodb-uri \
  spring.rabbitmq.password=@/vault/config/secrets/rabbitmq-password \
  spring.redis.password=@/vault/config/secrets/redis-password \
  management.endpoints.web.exposure.include="health,info,metrics,prometheus" \
  management.endpoint.metrics.enabled=true \
  management.metrics.export.prometheus.enabled=true \
  management.tracing.sampling.probability=1.0 \
  otel.exporter.otlp.endpoint="http://otel-collector:4317" \
  otel.service.name="spring-boot-sample"

# Store Vault credentials for Spring Boot
echo "Storing Vault credentials..."
deployment/vault-agent-injector created
cat > vault-agent-config.hcl <<EOL
vault {
  address = "https://vault:8200"
  tls_skip_verify = true
}

auto_auth {
  method "approle" {
    config = {
      role_id_file_path = "/vault/secrets/roleid"
      secret_id_file_path = "/vault/secrets/secretid"
      remove_secret_id_file_after_reading = false
    }
  }
}

template {
  destination = "/vault/secrets/application.properties"
  contents = <<EOH
{{- with secret "secret/spring-boot/application" }}
{{ range $key, $value := .Data.data }}
{{ $key }}={{ $value }}
{{ end }}
{{- end }}
  EOH
}
EOL

echo "Vault initialization complete!"
echo "Root Token: $ROOT_TOKEN"
echo "Role ID: $ROLE_ID"
echo "Secret ID: $SECRET_ID"
