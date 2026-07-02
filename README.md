# Kong Remote Auth Plugin

A Kong gateway plugin that authenticates incoming requests by forwarding a header to a remote authentication server. If the auth server returns `200 OK`, the request is proxied upstream. Otherwise, the client receives the appropriate `40x` error.

## How It Works

```
Client → Kong → [plugin forwards header to Auth Server]
                         │
                    200? → proxy request to upstream
                    40x? → return error to client
```

## Configuration

| Field | Required | Default | Description |
|---|---|---|---|
| `auth_server_url` | ✅ | — | URL of the remote auth server |
| `header_name` | ✅ | `Authorization` | Request header to forward to auth server |
| `header_value_override` | ❌ | `nil` | Static value to use instead of reading from request |
| `cache_ttl` | ❌ | `0` | Cache auth response for N seconds (0 = disabled) |
| `upstream_jwt_response_key` | ❌ | `nil` | JSON key to extract from auth server response |
| `upstream_jwt_header_name` | ❌ | `X-Auth-Token` | Header name for forwarding extracted JWT upstream |

## Features

- **Core:** Forward configurable header to remote auth server for validation
- **Header Override:** Optionally use a static header value instead of reading from the request
- **Response Caching:** Cache auth server responses in Kong's shared memory with configurable TTL
- **JWT Forwarding:** Extract a key (e.g. JWT) from auth server response and inject it as a header to the upstream service

## Project Structure

```
kong-plugin-remote-auth/
├── kong/
│   └── plugins/
│       └── remote-auth/
│           ├── schema.lua        # plugin configuration schema
│           └── handler.lua       # plugin logic (access phase)
├── spec/
│   └── remote-auth/
│       └── 01-integration_spec.lua   # integration tests
└── kong-plugin-remote-auth-0.1.0-1.rockspec
```


## Test Coverage

9 test cases × 2 database strategies (postgres, off) = 18 tests.

| Category | Test |
|---|---|
| Core Auth | Returns 401 when required header is missing |
| Core Auth | Proxies request when auth server returns 200 |
| Core Auth | Returns 403 when auth server returns 403 |
| Core Auth | Returns 401 when auth server returns 401 |
| Core Auth | Returns 502 when auth server is unreachable |
| Header Override | Uses override value even without header in request |
| Header Override | Uses override value instead of request header |
| Caching | Returns same result on repeated requests |
| JWT Extraction | Extracts token from response and forwards to upstream |
