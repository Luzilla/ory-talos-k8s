# ory-talos module

CUE module for timoni.sh that deploys [Ory Talos](https://github.com/ory/talos) OSS to Kubernetes.

See the top-level repo `README.md` for the bundle, usage, and CI details.

## Configuration

User-tunable values are in `templates/config.cue` (schema) and `values.cue`
(defaults). Required: `config` (talos `config.yaml` body) and `hmac`.

### JWKS (derived tokens)

Set `jwks` to a list of JWKS bodies (plain JSON). The module renders them
into a Secret and injects them as
`CREDENTIALS_DERIVED_TOKENS_JWT_SIGNING_KEYS_URLS` (`base64://` literals,
the only scheme Talos accepts).

The first key signs, all keys verify. To rotate:

1. Put the new JWKS first, keep the old one.
2. Drop the old one once its tokens have expired.

Each change restarts the pod. Set
`config.credentials.derived_tokens.jwt.signing_key_id` to pick the signing
key by `kid` instead of by order.

`signing_keys.urls` in `config` still works (the key lands in the
ConfigMap), but cannot be combined with `jwks`.

See [docs/bundles](https://github.com/Luzilla/ory-talos-k8s/tree/main/docs/bundles) for an example.

### Volume claim labels

> [!IMPORTANT]
> Upgrading from 0.3.0 or older.

Kubernetes does not allow changes to a StatefulSet's volume claim template.
Its labels default to the selector labels, which do not change between
module versions.

A StatefulSet created by module 0.3.0 or older has the module version in
these labels. To upgrade it in place, set `persistence.labels` to what is
live:

```sh
kubectl get sts ory-talos -o jsonpath='{.spec.volumeClaimTemplates[0].metadata.labels}'
```
