#!/bin/bash

# Create directory for auth files
mkdir -p auth

# Generate random passwords
ADMIN_PASSWORD=$(openssl rand -base64 16 | tr -dc 'a-zA-Z0-9' | head -c 16)
GRAFANA_ADMIN_PASSWORD=$(openssl rand -base64 16 | tr -dc 'a-zA-Z0-9' | head -c 16)
PROMETHEUS_PASSWORD=$(openssl rand -base64 16 | tr -dc 'a-zA-Z0-9' | head -c 16)
KIBANA_PASSWORD=$(openssl rand -base64 16 | tr -dc 'a-zA-Z0-9' | head -c 16)

# Create htpasswd files
echo "admin:$(openssl passwd -apr1 $ADMIN_PASSWORD)" > auth/nginx.htpasswd
echo "prometheus:$(openssl passwd -apr1 $PROMETHEUS_PASSWORD)" >> auth/nginx.htpasswd

# Create password files
echo "GF_SECURITY_ADMIN_PASSWORD=$GRAFANA_ADMIN_PASSWORD" > auth/grafana.env
echo "GF_SECURITY_ADMIN_USER=admin" >> auth/grafana.env

# Create prometheus auth config
cat > auth/prometheus.yml <<EOL
basic_auth_users:
  admin: $(echo -n "$ADMIN_PASSWORD" | sha256sum | cut -d' ' -f1)
EOL

# Create kibana auth config
cat > auth/kibana.htpasswd <<EOL
admin:{SHA}$(echo -n "$KIBANA_PASSWORD" | openssl dgst -sha1 -binary | base64)
EOL

# Print the generated credentials
echo "============================================="
echo "Generated Credentials:"
echo "---------------------------------------------"
echo "Prometheus Admin: admin / $ADMIN_PASSWORD"
echo "Grafana Admin: admin / $GRAFANA_ADMIN_PASSWORD"
echo "Kibana Admin: admin / $KIBANA_PASSWORD"
echo "============================================="
echo ""
echo "Make sure to save these credentials in a secure location!"
