storage "file" {
  path = "/vault/file"
}

listener "tcp" {
  address     = "0.0.0.0:8200"
  tls_cert_file = "/vault/config/certs/server.crt"
  tls_key_file  = "/vault/config/certs/server.key"
}

api_addr = "https://vault:8200"
ui = true

default_lease_ttl = "168h"
max_lease_ttl = "720h"
