package templates

import (
	corev1 "k8s.io/api/core/v1"
	timoniv1 "timoni.sh/core/v1alpha1"
	ls "github.com/luzilla/ory-talos-k8s/utils/litestream/litestream"
	"encoding/json"
	"strings"
)

// #Config defines the configuration values of the ory-talos module.
#Config: {
	kubeVersion!: string
	// Litestream's sidecar uses initContainers + restartPolicy: Always
	// (native sidecars, k8s 1.29+). When enabled, raise the floor; on
	// older clusters restartPolicy is ignored and the sidecar would
	// exit after replicate returns.
	clusterVersion: timoniv1.#SemVer & {
		#Version: kubeVersion
		if litestream.enabled {
			#Minimum: "1.29.0"
		}
		if !litestream.enabled {
			#Minimum: "1.20.0"
		}
	}

	moduleVersion!: string

	metadata: timoniv1.#Metadata & {#Version: moduleVersion}
	metadata: labels:       timoniv1.#Labels
	metadata: annotations?: timoniv1.#Annotations

	selector: timoniv1.#Selector & {#Name: metadata.name}

	// tag: v26.2.0 — kept for log lines / readability only. The digest is
	// the source of truth. Bump BOTH when upgrading.
	image!: timoniv1.#Image

	// Structured talos config. Validated against the upstream JSON schema
	// (see talos_schema.cue). The init container's DB_DSN env is sourced
	// from config.db.dsn so there is one source of truth. Note: `secrets`
	// is deliberately absent from the schema — HMAC comes from `hmac`
	// below and is injected via env.
	config!: #TalosConfig

	// HMAC secret. Rendered into a k8s Secret and injected as
	// SECRETS_HMAC_CURRENT (Talos's env-var override). Must be >= 32
	// chars when set. The empty default lets `timoni mod vet` pass with
	// no user values; #Instance turns "empty at render time" into a
	// build error so consumers cannot ship the placeholder.
	hmac!: "" | strings.MinRunes(32)

	// Retired HMAC secrets, kept for signature verification while
	// callers migrate to a new `hmac`. Each entry must be >= 32 chars.
	// Injected as SECRETS_HMAC_RETIRED (comma-separated) and only
	// rendered when the list is non-empty.
	hmacRetired: [...strings.MinRunes(32)]

	// JWKS bodies (plain JSON) for derived tokens. The first key signs
	// (unless config sets signing_key_id), all keys verify. To rotate:
	// put the new JWKS first, drop the old one once its tokens expired.
	// Rendered into a k8s Secret and injected as
	// CREDENTIALS_DERIVED_TOKENS_JWT_SIGNING_KEYS_URLS (base64://
	// literals, comma-separated) — the only scheme Talos accepts.
	jwks: [...string]

	// Fails the build unless every entry is a JWKS: a non-empty `keys`
	// list where each key has an allowed `kty`. A missing field falls
	// back to [] or "", so it conflicts as well.
	_jwksKty: [for j in jwks {
		let doc = json.Unmarshal(j)
		let keys = *doc.keys | []
		[for k in keys {#JwkKty & (*k.kty | "")}] & [_, ...]
	}]

	persistence: {
		size:             *"1Gi" | string
		storageClassName: *"" | string
		accessModes: *["ReadWriteOnce"] | [...string]

		// Labels of the volume claim template. Kubernetes forbids
		// changing them after the StatefulSet is created, so they must
		// not follow the module version. Defaults to the selector
		// labels. Set this to the labels of a live StatefulSet to keep
		// upgrading it in place.
		labels?: {[string]: string}
	}

	resources: timoniv1.#ResourceRequirements & {
		requests: {
			cpu:    *"100m" | timoniv1.#CPUQuantity
			memory: *"128Mi" | timoniv1.#MemoryQuantity
		}
		limits: {
			cpu:    *"500m" | timoniv1.#CPUQuantity
			memory: *"512Mi" | timoniv1.#MemoryQuantity
		}
	}

	// Resources for the db-init container. Migrations are short-lived but
	// can be I/O heavy on first run; keep defaults modest.
	initResources: timoniv1.#ResourceRequirements & {
		requests: {
			cpu:    *"50m" | timoniv1.#CPUQuantity
			memory: *"64Mi" | timoniv1.#MemoryQuantity
		}
		limits: {
			cpu:    *"250m" | timoniv1.#CPUQuantity
			memory: *"256Mi" | timoniv1.#MemoryQuantity
		}
	}

	securityContext: corev1.#SecurityContext & {
		allowPrivilegeEscalation: *false | true
		privileged:               *false | true
		capabilities: {
			drop: *["ALL"] | [...string]
			add: *["NET_BIND_SERVICE"] | [...string]
		}
	}

	podAnnotations?: {[string]: string}

	imagePullSecrets?: [...timoniv1.#ObjectReference]

	// Optional Litestream sidecar. Defaults to disabled. When the user
	// opts in and fills in bucket/region/credentials, the library's
	// `valid` gate flips to true and the module renders the ConfigMap,
	// Secret, sidecar container, and config volume.
	//
	// dbPath is derived from config.db.dsn — the DSN is the single source
	// of truth for where Talos writes its SQLite file.
	litestream: ls.#Config & {
		dbPath: strings.Split(strings.TrimPrefix(config.db.dsn, "sqlite3://"), "?")[0]
	}
}

// Key types accepted in `jwks`.
#JwkKty: "OKP" | "EC" | "oct"

// #Instance takes the config values and outputs the Kubernetes objects.
#Instance: {
	config: #Config

	// Reject an empty hmac at render time. #Config allows "" so
	// `timoni mod vet` (no user values) passes; a real build/apply
	// without an override fails here with a clear message instead of
	// silently shipping an empty Secret.
	if config.hmac == "" {
		_hmacRequired: "values.hmac must be set to a >=32 char secret" & ""
	}

	// The env var from `jwks` silently overrides signing_keys.urls in
	// the config file, so refuse to render both.
	let _configJwksUrls = *config.config.credentials.derived_tokens.jwt.signing_keys.urls | []
	if len(config.jwks) > 0 && len(_configJwksUrls) > 0 {
		_jwksConflict: "set either values.jwks or config.credentials.derived_tokens.jwt.signing_keys.urls, not both" & ""
	}

	objects: {
		cm: #ConfigMap & {#config: config}
		hmacSec: #HmacSecret & {#config: config}
		svc: #Service & {#config: config}
		svch: #ServiceHeadless & {#config: config}

		if len(config.jwks) > 0 {
			jwksSec: #JwksSecret & {#config: config}
		}

		if config.litestream.valid {
			lsCm: ls.#ConfigMap & {
				#config: config.litestream
				#Meta:   config.metadata
			}
			lsSec: ls.#Secret & {
				#config: config.litestream
				#Meta:   config.metadata
			}
		}

		// StatefulSet references the hashed names off the rendered
		// ConfigMap / Secret objects — any content change flips the
		// name and triggers a rolling restart.
		sts: #StatefulSet & {
			#config: config
			#names: {
				configMap: objects.cm.metadata.name
				hmac:      objects.hmacSec.metadata.name
				if len(config.jwks) > 0 {
					jwks: objects.jwksSec.metadata.name
				}
			}
			if config.litestream.valid {
				#lsNames: {
					configMap: objects.lsCm.metadata.name
					secret:    objects.lsSec.metadata.name
				}
			}
		}
	}
}
