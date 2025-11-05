# Vault HA Configuration with Integrated Storage (Raft)
storage "raft" {
  path    = "/vault/file"
  node_id = "node1"
  retry_join {
    auto_join = "provider=aws region=us-east-1 tag_key=vault tag_value=server"
  }
}

# TCP Listener with TLS
listener "tcp" {
  address       = "0.0.0.0:8200"
  cluster_address = "0.0.0.0:8201"
  tls_cert_file = "/vault/config/certs/server.crt"
  tls_key_file  = "/vault/config/certs/server.key"
  tls_client_ca_file = "/vault/config/certs/ca.crt"
  tls_min_version = "tls12"
  tls_cipher_suites = "TLS_ECDHE_RSA_WITH_AES_128_GCM_SHA256,TLS_ECDHE_RSA_WITH_AES_256_GCM_SHA384,TLS_ECDHE_RSA_WITH_CHACHA20_POLY1305_SHA256"
}

# API and Cluster addresses
api_addr = "https://vault:8200"
cluster_addr = "https://vault:8201"
ui = true

# Telemetry
telemetry {
  prometheus_retention_time = "30s"
  disable_hostname = true
  unauthenticated_metrics_access = false
}

# Audit Logging
log_level = "info"
log_format = "json"

# Audit Devices
# File Audit Device
audit "file" {
  type = "file"
  path = "/vault/audit/audit.log"
  format = "json"
  hmac_accessor = true
  log_raw = true
}

# Optional: Syslog Audit Device (uncomment to enable)
# audit "syslog" {
#   type = "syslog"
#   facility = "LOCAL0"
#   tag = "vault"
#   format = "json"
# }

# High Availability Settings
cluster_name = "vault-cluster-prod"
default_lease_ttl = "768h"
max_lease_ttl = "8760h"

# Seal Configuration (for auto-unseal)
# Uncomment and configure with your KMS provider
# seal "awskms" {
#   region     = "us-east-1"
#   kms_key_id = "alias/vault-unseal-key"
# }

# Service Registration (for auto-join and health checks)
service_registration "consul" {
  address = "consul:8500"
  service = "vault"
  service_tags = ["vault", "prod"]
  disable_registration = false
}

# Disable MLock for containerized environments
disable_mlock = true
