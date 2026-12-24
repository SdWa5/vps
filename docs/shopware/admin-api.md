# Admin API

## User credentials (password grant)

For scripting and one-off automation. Token expires after 10 minutes.

```bash
TOKEN=$(curl -s -X POST https://sdwa5.org/api/oauth/token \
  -H "Content-Type: application/json" \
  -d '{"grant_type":"password","client_id":"administration","username":"admin","password":"<admin-password>"}' \
  | python3 -c "import sys,json; print(json.load(sys.stdin)['access_token'])")

curl -s https://sdwa5.org/api/product \
  -H "Authorization: Bearer $TOKEN"
```

## Integration (client credentials grant)

Integration "Claude MCP" (admin=true) registered in `~/.claude.json` (project scope) as `shopware-admin-mcp`
MCP server. Each machine gets an integration of its own, so one key can be withdrawn alone. A machine without the
MCP server keeps the same structure in a file of mode 600 and names it for the scripts of `tools/shopware/`:

```bash
export SHOPWARE_MCP_CONFIG=~/.config/sdwa5-shopware-api.json
```

A new integration is created in the admin under Settings, Integrations. Its secret is shown only until it is saved.

```bash
TOKEN=$(curl -s -X POST https://sdwa5.org/api/oauth/token \
  -H "Content-Type: application/json" \
  -d '{"grant_type":"client_credentials","client_id":"<accessKey>","client_secret":"<secretAccessKey>"}' \
  | python3 -c "import sys,json; print(json.load(sys.stdin)['access_token'])")
```

MCP tools: `product_list/get/create/update`, `category_list/create/update/delete`, `order_list/detail/update`,
`sales_channel_list/update`, `theme_config_get/change`, `upload_media_by_url`, `dal_aggregate`, `fetch_entity_list`,
`fetch_single_entity_schema`

The [local mirror](image.md#mirror) knows the integrations of its backup only, so a rehearsal gets one of its own. The
file lies in the mirror's folder, which `purge` removes:

```bash
key_file=~/.local/share/sdwa5-shopware-dev/integration.env
(umask 077 && tools/shopware/dev-instance.sh console integration:create rehearsal --admin > "$key_file")

export SW_API_URL=http://localhost:8090
export SW_API_CLIENT_ID="$(sed -n 's/^SHOPWARE_ACCESS_KEY_ID=//p' "$key_file")"
export SW_API_CLIENT_SECRET="$(sed -n 's/^SHOPWARE_SECRET_ACCESS_KEY=//p' "$key_file")"
```

## Key API patterns

```bash
# Search / filter
POST /api/search/product   body: {"filter":[{"type":"equals","field":"active","value":true}]}

# PATCH requires versionId on cms_slot
PATCH /api/cms-slot/<id>   body: {"versionId":"0fa91ce3e96a4bc2be4bd9ce752c3425", ...}

# CMS slot with bilingual content
PATCH /api/cms-slot/<id>   body: {"versionId":"...", "translations": {"<langId>": {"config": {"content": {"value": "<html>", "source": "static"}}}}}

# Snippet override (per locale)
POST /api/snippet   body: {"setId":"<snippetSetId>","translationKey":"<key>","value":"<val>","author":"user"}
# Known snippet keys: detail.reachable = "No longer available" label on out-of-stock products (isCloseout=true, stock=0)

# System config
POST /api/_action/system-config   body: {"null":{"core.basicInformation.shopName":"SdWa5"}}

# Clear HTTP cache
DELETE /api/_action/cache
```
