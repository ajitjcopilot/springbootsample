#!/bin/bash
set -e

# Create necessary directories
mkdir -p certs auth data/elasticsearch data/prometheus data/grafana logs/nginx

# Generate SSL certificates
echo "Generating SSL certificates..."
./generate-certs.sh

# Generate secure passwords
echo "Generating secure passwords..."
source .env

# Generate hashed passwords for Nginx
echo "Generating Nginx authentication files..."
mkdir -p auth
htpasswd -b -c auth/nginx.htpasswd admin "$ADMIN_PASSWORD"
htpasswd -b auth/nginx.htpasswd prometheus "$PROMETHEUS_PASSWORD"

# Generate Prometheus web config
cat > auth/prometheus.yml <<EOL
basic_auth_users:
  admin: $(echo -n "$ADMIN_PASSWORD" | sha256sum | cut -d' ' -f1)
EOL

# Generate Kibana htpasswd
echo "admin:{SHA}$(echo -n "$KIBANA_PASSWORD" | openssl dgst -sha1 -binary | base64)" > auth/kibana.htpasswd

# Generate Elasticsearch certificates
echo "Generating Elasticsearch certificates..."
docker run --rm -v "$(pwd)/certs:/usr/share/elasticsearch/config/certs" \
  docker.elastic.co/elasticsearch/elasticsearch:8.8.0 \
  /bin/sh -c " \
    bin/elasticsearch-certutil cert --silent --pem \
    -out /usr/share/elasticsearch/config/certs/elastic-certificates.zip \
    && unzip /usr/share/elasticsearch/config/certs/elastic-certificates.zip -d /usr/share/elasticsearch/config/certs \
    && chown -R 1000:0 /usr/share/elasticsearch/config/certs \
    && rm /usr/share/elasticsearch/config/certs/elastic-certificates.zip
  "

# Set proper permissions
echo "Setting file permissions..."
chmod 600 certs/* auth/*
chmod 700 certs auth
chmod 750 data logs

# Create .env file if it doesn't exist
if [ ! -f .env ]; then
  echo "Creating .env file with default values..."
  cat > .env <<EOL
# Application Admin User
ADMIN_PASSWORD=$(openssl rand -base64 16 | tr -dc 'a-zA-Z0-9' | head -c 16)

# Grafana
GRAFANA_ADMIN_PASSWORD=$(openssl rand -base64 16 | tr -dc 'a-zA-Z0-9' | head -c 16)

# Elasticsearch
ELASTIC_PASSWORD=$(openssl rand -base64 16 | tr -dc 'a-zA-Z0-9' | head -c 16)

# Passwords for services
PROMETHEUS_PASSWORD=$(openssl rand -base64 16 | tr -dc 'a-zA-Z0-9' | head -c 16)
KIBANA_PASSWORD=$(openssl rand -base64 16 | tr -dc 'a-zA-Z0-9' | head -c 16)

# Encryption Keys (change these in production)
ENCRYPTION_KEY=$(openssl rand -hex 16)
KIBANA_ENCRYPTION_KEY=$(openssl rand -hex 16)

# TLS Configuration
TLS_ENABLED=true
TLS_CERT_PATH=./certs
TLS_KEYSTORE_PASSWORD=changeit

# Network Configuration
NETWORK_MODE=bridge

# Storage Configuration
ELASTICSEARCH_DATA_PATH=./data/elasticsearch
PROMETHEUS_DATA_PATH=./data/prometheus
GRAFANA_DATA_PATH=./data/grafana

# Logging
LOG_LEVEL=INFO
LOG_PATH=./logs

# Timezone
TZ=UTC
EOL
fi

echo "Security setup complete!"
echo "Generated credentials are stored in .env file"
echo "Make sure to keep this file secure and back it up!"
