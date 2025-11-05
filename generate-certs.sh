#!/bin/bash

# Create directory for certificates
mkdir -p certs

# Generate Root CA
openssl req -x509 -nodes -new -sha256 -days 1024 -newkey rsa:2048 -keyout certs/RootCA.key -out certs/RootCA.pem -subj "/C=US/CN=Observability-Root-CA"

# Generate server certificate
openssl x509 -req -sha256 -days 1024 -in <(cat <<EOF | openssl req -new -nodes
echo "[req]\ndistinguished_name=req\n[SAN]\nsubjectAltName=DNS:localhost,DNS:prometheus,DNS:grafana,DNS:kibana,DNS:zipkin\n" > certs/openssl.cnf

openssl req -new -nodes -newkey rsa:2048 \
  -keyout certs/server.key \
  -out certs/server.csr \
  -subj "/C=US/ST=State/L=City/O=Organization/CN=localhost" \
  -config certs/openssl.cnf \
  -reqexts SAN

openssl x509 -req -in certs/server.csr \
  -CA certs/RootCA.pem \
  -CAkey certs/RootCA.key \
  -CAcreateserial \
  -out certs/server.crt \
  -days 365 \
  -sha256 \
  -extfile <(printf "subjectAltName=DNS:localhost,DNS:prometheus,DNS:grafana,DNS:kibana,DNS:zipkin")

echo "Certificates generated in certs/ directory"
