// Golden fixture: values used by `make build` and `make test` to render
// tests/golden/manifests.yaml.

package main

values: {
	config: {
		serve: http: {
			host: "0.0.0.0"
			port: 4420
			request_log: exclude_health_endpoints: true
			cors: {
				enabled: true
				allowed_origins: ["http://localhost:3001"]
				allowed_methods: ["GET", "POST", "PUT", "DELETE", "PATCH"]
				allowed_headers: ["Content-Type", "Authorization"]
				exposed_headers: ["Content-Type"]
				allow_credentials: true
				max_age:           86400
				debug:             false
			}
		}

		credentials: {
			issuer: "https://api.talos.local"
			api_keys: {
				default_ttl: "720h"
				max_ttl:     "8760h"
				prefix: {
					current: "talos"
					retired: []
				}
			}
			derived_tokens: {
				default_ttl: "1h"
				macaroon: prefix: {
					current: "mc"
					retired: []
				}
			}
		}

		db: dsn: "sqlite3:///var/lib/talos/talos.db?_journal_mode=WAL"

		log: {
			level:  "info"
			format: "json"
		}
	}

	hmac: "docker-compose-hmac-secret-minimum-32-chars-long"

	hmacRetired: [
		"previous-hmac-secret-minimum-32-chars-long",
		"older-hmac-secret-minimum-32-chars-long-a",
	]

	// First entry signs, second is a retired key kept for verification.
	jwks: [
		"""
			{
			  "keys": [
			    {
			      "alg": "EdDSA",
			      "crv": "Ed25519",
			      "d": "abzjl5CRTugasJ7d8AW2rJoawPgAinScigVvD9QD7Zk",
			      "kid": "key-b",
			      "kty": "OKP",
			      "use": "sig",
			      "x": "9sB3OkUz9ftHWbVxXlQ7LefZgeWSl5WIx2xNHkL1rBI"
			    }
			  ]
			}
			""",
		"""
			{
			  "keys": [
			    {
			      "alg": "EdDSA",
			      "crv": "Ed25519",
			      "d": "9wU3_WztvlwMx4Hi_7glIWncOW6UHGb9jlCt6DfEFkc",
			      "kid": "docker-dev-001",
			      "kty": "OKP",
			      "use": "sig",
			      "x": "4kSA7m5NcbqCP-ffO_4hP3kl4pt4g--3QCmsBl3oNeU"
			    }
			  ]
			}
			""",
	]

	persistence: size: "1Gi"
}
