# Phatcrack API Documentation

**Base URL:** `https://phatcrack.nibble.internal/api/v1`  
**Auth:** Session-based cookie auth (set on login). Some endpoints require specific roles.  
**Content-Type:** `application/json` unless otherwise noted.

> ⚠️ There is no OpenAPI/Swagger spec. This document was generated from source code (`api/internal/controllers/` and `common/pkg/apitypes/`).

---

## 1. Authentication

Phatcrack supports **two** authentication methods:

### Method A: Session Cookie (login-based)

Log in with username/password to get a session cookie, then reuse it on subsequent requests.

```bash
# Login — saves session cookie
curl -c cookies.txt -X POST https://phatcrack.nibble.internal/api/v1/auth/login/credentials \
  -H 'Content-Type: application/json' \
  -d '{"username":"admin","password":"changeme"}'

# Use the cookie on subsequent requests
curl -b cookies.txt https://phatcrack.nibble.internal/api/v1/listfiles/all
```

- Session timeout: **30 minutes idle** / **4 hours max lifetime**
- Works for all user endpoints (projects, listfiles, attacks, etc.)

### Method B: API Key / Bearer Token (service account — best for automation)

An admin creates a service account, which returns an API key. Use it as a `Bearer` token on every request — no session cookie, no session expiry:

```bash
# 1. Admin creates a service account
curl -b admin-cookies.txt -X POST https://phatcrack.nibble.internal/api/v1/admin/user/create-service-account \
  -H 'Content-Type: application/json' \
  -d '{"username":"my-bot","roles":["service_account"]}'
# Response: { "id": "...", "username": "my-bot", "api_key": "pk_..." }

# 2. Use the API key as a Bearer token
curl -H "Authorization: Bearer pk_..." \
  https://phatcrack.nibble.internal/api/v1/listfiles/all
```

- The account must have the `service_account` role (enforced by middleware)
- Service accounts are `mfa_exempt` — no MFA required
- Stateless per-request auth; ideal for long-running bots/scripts

### `GET /auth/ping`
Auth health check. Returns `"pong auth"`.

### `PUT /auth/refresh`
Refresh the session. Returns `AuthWhoamiResponseDTO`.

### `POST /auth/login/credentials`
Log in with username/password.

**Request** (`AuthLoginRequestDTO`):
```json
{
  "username": "string (4-64 chars)",
  "password": "string"
}
```

**Response** (`AuthLoginResponseDTO`):
```json
{
  "user": { "id": "uuid", "username": "string", "roles": ["string"], "is_password_locked": bool },
  "is_awaiting_mfa": bool,
  "requires_password_change": bool,
  "requires_mfa_enrollment": bool
}
```

### `POST /auth/logout`
Destroy the session. Returns `"Goodbye"`.

### `GET /auth/whoami`
Return current user + MFA/password-change state. Returns `AuthWhoamiResponseDTO`.

### `POST /auth/change-temporary-password`
For users with `requires_password_change` role.  
**Request** (`AuthChangePasswordRequestDTO`):
```json
{
  "old_password": "string (min 16, max 128)",
  "new_password": "string (min 16, max 128)"
}
```

### MFA (WebAuthn only)

| Endpoint | Method | Description |
|----------|--------|-------------|
| `/auth/mfa/is-awaiting-challenge` | GET | Returns `true` if MFA challenge is pending |
| `/auth/mfa/start-enrollment` | POST | Query param `method=webauthn`. Returns WebAuthn credential creation options (blob) |
| `/auth/mfa/finish-enrollment` | POST | Query param `method=webauthn`. Completes enrollment |
| `/auth/mfa/start-challenge` | POST | Query param `method=webauthn`. Returns challenge assertion (blob) |
| `/auth/mfa/finish-challenge` | POST | Query param `method=webauthn`. Completes MFA login |

### OIDC

| Endpoint | Method | Description |
|----------|--------|-------------|
| `/auth/login/oidc/start` | GET | Redirects to OIDC provider. Query param `redir` for post-login redirect |
| `/auth/login/oidc/callback` | POST | OIDC provider callback (code + state) |

---

## 2. Configuration (Public)

### `GET /config/public`
Returns public-facing config (no auth required).

**Response** (`PublicConfigDTO`):
```json
{
  "auth": {
    "enabled_methods": ["credentials", "oidc"],
    "oidc": { "prompt": "string" }
  },
  "general": {
    "is_maintenance_mode": false,
    "maximum_uploaded_file_size": 10000000000,
    "maximum_uploaded_file_line_scan_size": 500000000
  }
}
```

---

## 3. Listfiles (Wordlists & Rulefiles)

Base path: `/api/v1/listfiles`

### `GET /listfiles/all`
List all public listfiles. Returns `GetAllListfilesDTO`.

**Response:**
```json
{
  "listfiles": [
    {
      "id": "uuid",
      "file_type": "Wordlist|Rulefile",
      "name": "string",
      "size_in_bytes": int,
      "lines": int,
      "available_for_use": bool,
      "pending_delete": bool,
      "created_by_user_id": "uuid",
      "associated_project_id": "uuid|null"
    }
  ]
}
```

### `POST /listfiles/upload`
Upload a wordlist or rulefile. **multipart/form-data**.

| Field | Type | Required | Description |
|-------|------|----------|-------------|
| `file` | file | Yes | The wordlist/rulefile content |
| `file-type` | string | Yes | `Wordlist` or `Rulefile` |
| `file-name` | string | Yes | Display name (max 255 chars) |
| `file-line-count` | string | No | Line count; auto-detected if omitted (files ≤100 MB only) |
| `project-id` | uuid | No | Attach to a specific project |

**Response** (`ListfileUploadResponseDTO`): `201 Created` with the created `ListfileDTO`.

**Limits:**
- Max file size: 10 GB (configurable; admins have no limit)
- Auto line-count detection only for files ≤100 MB; larger files require `file-line-count`

### `GET /listfiles/:id`
Get a single listfile by ID. Returns `ListfileDTO`. Requires access if attached to a project.

### `DELETE /listfiles/:id`
Delete a listfile. Owner or admin required. Returns `"ok"`.

### `GET /project/:id/listfiles`
List all listfiles available to a project (sorted by line count desc). Returns `GetAllListfilesDTO`.

---

## 4. Projects

Base path: `/api/v1/project`

### `GET /project/all`
List all projects the user has access to. Returns `ProjectResponseMultipleDTO`.

### `POST /project/create`
Create a project.

**Request** (`ProjectCreateRequestDTO`):
```json
{
  "name": "string (3-64, standardname)",
  "description": "string (printable ASCII, max 1000)"
}
```

**Response:** `201 Created` with `ProjectDTO`.

### `GET /project/:id`
Get a project by ID. Returns `ProjectDTO`.

### `DELETE /project/:id`
Delete a project. Owner or admin required. Stops all running jobs. Returns `"ok"`.

### Project shares

| Endpoint | Method | Description |
|----------|--------|-------------|
| `/project/:id/shares` | GET | List users the project is shared with (`ProjectSharesDTO`) |
| `/project/:id/shares` | POST | Share with a user. Body: `{ "user_id": "uuid" }` |
| `/project/:proj-id/shares/:user-id` | DELETE | Remove a user's access |

---

## 5. Hashlists

Base path: `/api/v1/hashlist` (also reachable via `/project/:id/hashlists`)

### `POST /hashlist/create`
Create a hashlist and validate/normalize hashes.

**Request** (`HashlistCreateRequestDTO`):
```json
{
  "project_id": "uuid",
  "name": "string (3-64, standardname)",
  "hash_type": int,           // hashcat hash type ID (see /hashcat/hashtypes)
  "input_hashes": ["string"], // min 1, each min 4 chars
  "has_usernames": bool
}
```

**Response** (`HashlistCreateResponseDTO`): `201 Created`
```json
{
  "id": "uuid",
  "num_populated_from_potfile": int
}
```

### `GET /hashlist/:hashlist-id`
Get a hashlist (with hashes). Returns `HashlistDTO`.

**HashlistDTO:**
```json
{
  "id": "uuid",
  "project_id": "uuid",
  "name": "string",
  "time_created": int64,
  "hash_type": int,
  "hashes": [
    {
      "id": "uuid",
      "username": "string",
      "input_hash": "string",
      "normalized_hash": "string",
      "is_cracked": bool,
      "is_unexpected": bool,
      "plaintext_hex": "string"
    }
  ],
  "version": uint,
  "has_usernames": bool
}
```

### `POST /hashlist/:hashlist-id/append`
Append hashes to an existing hashlist.

**Request** (`HashlistAppendRequestDTO`):
```json
{
  "input_hashes": ["string"]
}
```

**Response** (`HashlistAppendResponseDTO`):
```json
{
  "num_new_hashes": int,
  "num_populated_from_potfile": int
}
```

### `DELETE /hashlist/:hashlist-id`
Delete a hashlist. Stops all related jobs. Returns `"ok"`.

### `GET /project/:proj-id/hashlists`
List all hashlists for a project. Returns `HashlistResponseMultipleDTO`.

---

## 6. Attacks

Base path: `/api/v1/attack`

### `POST /attack/create`
Create a new attack from a hashlist.

**Request** (`AttackCreateRequestDTO`):
```json
{
  "hashlist_id": "uuid",
  "is_distributed": bool,
  "hashcat_params": {
    "attack_mode": 0,              // 0=dict, 1=combinator, 3=mask, 6=hybrid, 7=hybrid
    "hash_type": int,              // overridden to match hashlist
    "mask": "string",
    "mask_increment": bool,
    "mask_increment_min": uint,
    "mask_increment_max": uint,
    "mask_custom_charsets": ["string"],
    "wordlist_filenames": ["uuid"], // references listfile IDs (type Wordlist)
    "rules_filenames": ["uuid"],    // references listfile IDs (type Rulefile)
    "additional_args": [],
    "optimized_kernels": bool,
    "slow_candidates": bool,
    "enable_loopback": bool,
    "skip": int64,
    "limit": int64
  }
}
```

**Response:** `201 Created` with `AttackDTO`.

### `GET /attack/:attack-id`
Get an attack. Returns `AttackDTO`.

### `GET /attack/all-initialising`
List all attacks for the current user (with project/hashlist tree). Returns `AttackIDTreeMultipleDTO`.

### `GET /attack/:attack-id/jobs`
List all jobs for an attack. Query param `includeRuntimeData` optional. Returns `JobMultipleDTO`.

### `PUT /attack/:attack-id/start`
Start an attack. Schedules jobs across online agents.

**Response** (`AttackStartResponseDTO`):
```json
{
  "new_job_ids": ["uuid"],
  "still_processing": bool   // true if still scheduling (HTTP 202)
}
```

Returns `200` on success, `202` if still processing, `503` if maintenance mode or no agents.

### `PUT /attack/:attack-id/restart-failed-jobs`
Re-schedule all failed jobs for an attack. Returns `"ok"`.

### `DELETE /attack/:attack-id/stop`
Stop all jobs for an attack. Returns `"ok"`.

### `DELETE /attack/:attack-id`
Delete an attack. Stops all related jobs. Returns `"ok"`.

### `GET /hashlist/:hashlist-id/attacks`
List all attacks for a hashlist. Returns `AttackMultipleDTO`.

### `GET /hashlist/:hashlist-id/attacks-with-jobs`
List attacks with their jobs. Returns `AttackWithJobsMultipleDTO`.

---

## 7. Jobs

Base path: `/api/v1/job`

### `GET /job/all-running`
List all running jobs for the current user. Returns `RunningJobsForUserResponseDTO`.

### `GET /job/running-count-per-user`
List running job counts per user (admin). Returns `RunningJobCountPerUsersDTO`.

### `GET /job/:job-id`
Get a single job. Query param `includeRuntimeData` optional. Returns `JobDTO`.

**JobDTO:**
```json
{
  "id": "uuid",
  "hashlist_version": uint,
  "attack_id": "uuid",
  "hashcat_params": { ... },
  "target_hashes": ["string"],
  "hash_type": int,
  "runtime_data": {
    "start_request_time": "time",
    "started_time": "time",
    "stopped_time": "time",
    "status": "string",
    "stop_reason": "string",
    "error_string": "string",
    "cmd_line": "string",
    "output_lines": [{ "stream": "string", "line": "string" }],
    "status_updates": [...]
  },
  "runtime_summary": {
    "hashrate": int,
    "estimated_time_remaining": int64,
    "percent_complete": float32,
    "started_time": int64,
    "stopped_time": int64,
    "cmd_line": "string"
  },
  "assigned_agent_id": "uuid|null"
}
```

---

## 8. Attack Templates

Base path: `/api/v1/attack-template`

| Endpoint | Method | Description |
|----------|--------|-------------|
| `/attack-template/all` | GET | List all templates + sets |
| `/attack-template/create` | POST | Create a template (`AttackTemplateCreateRequestDTO`) |
| `/attack-template/create-set` | POST | Create a template set (`AttackTemplateCreateSetRequestDTO`) |
| `/attack-template/:id` | PUT | Update template or set (`AttackTemplateUpdateRequestDTO`) |
| `/attack-template/:id` | DELETE | Delete template or set |

---

## 9. Agents

Base path: `/api/v1/agent` (admin UI) and `/api/v1/agent-handler` (agent protocol)

### `GET /agent/all`
List all connected agents. Returns `AgentGetAllResponseDTO`.

**AgentDTO:**
```json
{
  "id": "uuid",
  "name": "string",
  "is_maintenance_mode": bool,
  "agent_info": {
    "status": "string",
    "version": "string",
    "last_checkin": int64,
    "available_listfiles": [{ "name": "string", "size": int }],
    "active_job_ids": ["string"]
  },
  "agent_devices": [
    { "device_id": int, "device_name": "string", "device_type": "string", "speed": int, "util": int, "temp": int }
  ]
}
```

### Agent registration (used by `phatcrack-agent install`)

Base path: `/api/v1/agent-handler`

| Endpoint | Method | Auth | Description |
|----------|--------|------|-------------|
| `/agent-handler/register` | POST | Authorization header = registration key | Register a new agent. Returns `{ name, id, key }` |
| `/agent-handler/ws` | GET | Authorization header = agent auth key | WebSocket for agent command/control |
| `/agent-handler/download-file/:id` | GET | Authorization header = agent auth key | Download a listfile/hashcat file by ID |

Agent registration keys are created via the admin API (`POST /admin/agent-registration-key/create`).

---

## 10. Users

### `GET /user/all`
List all users (minimal info). Returns `UsersGetAllResponseDTO`.

### `GET /account/whoami` (in auth group)
See section 1.

---

## 11. Account (self-service)

### `PUT /account/change-password`
Change your own password.

**Request** (`AccountChangePasswordRequestDTO`):
```json
{
  "current_password": "string",
  "new_password": "string (min 16, max 128)"
}
```

Returns `"ok"`.

---

## 12. Admin

Base path: `/api/v1/admin` — requires `admin` role.

### Config
| Endpoint | Method | Description |
|----------|--------|-------------|
| `/admin/config` | GET | Get full admin config (`AdminConfigResponseDTO`) |
| `/admin/config` | PUT | Update config (`AdminConfigRequestDTO`) |

### Users
| Endpoint | Method | Description |
|----------|--------|-------------|
| `/admin/user/all` | GET | List all users (`AdminGetAllUsersResponseDTO`) |
| `/admin/user/create` | POST | Create user (`AdminUserCreateRequestDTO`) → `AdminUserCreateResponseDTO` |
| `/admin/user/create-service-account` | POST | Create service account with API key → `AdminServiceAccountCreateResponseDTO` |
| `/admin/user/:id` | PUT | Update user (`AdminUserUpdateRequestDTO`) |
| `/admin/user/:id/password` | PUT | Lock/generate password (`{ "action": "remove|generate" }`) |
| `/admin/user/:id` | DELETE | Delete user |

### Agents
| Endpoint | Method | Description |
|----------|--------|-------------|
| `/admin/agent/create` | POST | Create agent (`AdminAgentCreateRequestDTO`) → `{ name, id, key }` |
| `/admin/agent/:id` | DELETE | Delete agent |
| `/admin/agent/:id/set-maintenance-mode` | PUT | `{ "is_maintenance_mode": bool }` |

### Agent registration keys
| Endpoint | Method | Description |
|----------|--------|-------------|
| `/admin/agent-registration-key/create` | POST | Create key (`AdminAgentRegistrationKeyCreateRequestDTO`) |
| `/admin/agent-registration-key/all` | GET | List keys |
| `/admin/agent-registration-key/:id` | DELETE | Delete key |

### Other admin
| Endpoint | Method | Description |
|----------|--------|-------------|
| `/admin/version` | GET | Server version |
| `/admin/whoami` | GET | Current user object |

---

## 13. Hashcat Utilities

Base path: `/api/v1/hashcat`

| Endpoint | Method | Description |
|----------|--------|-------------|
| `/hashcat/ping` | GET | Health check (`"pong"`) |
| `/hashcat/hashtypes` | GET | Get all supported hash types (`HashTypesDTO`) |
| `/hashcat/detect-hashtype` | POST | Detect possible hash types for a sample hash |
| `/hashcat/verify-hashes` | POST | Validate hashes against a type |
| `/hashcat/normalize-hashes` | POST | Normalize hashes for a type |

**Detect request** (`DetectHashTypeRequestDTO`):
```json
{ "test_hash": "string", "has_username": bool }
```

---

## 14. Potfile

### `POST /potfile/search`
Search the potfile for cracked hashes.

**Request** (`PotfileSearchRequestDTO`):
```json
{ "hashes": ["string"] }
```

**Response** (`PotfileSearchResponseDTO`):
```json
{
  "results": [
    { "hash": "string", "hash_type": uint, "plaintext_hex": "string", "found": bool }
  ]
}
```

---

## 15. E2E (test only)

### `POST /e2e/wipe`
Requires `X-E2E-Key` header. Wipes the database and resets config. Test use only.

---

## 16. Error Handling

Errors return standard HTTP status codes with a JSON or plain-text body. Common codes:

| Code | Meaning |
|------|---------|
| 400 | Bad request (validation error, invalid multipart, etc.) |
| 401 | Unauthorized (missing/invalid session or auth key) |
| 403 | Forbidden (insufficient role or project access) |
| 404 | Not found |
| 409 | Conflict (e.g. duplicate username) |
| 500 | Internal server error |
| 503 | Maintenance mode / no agents available |

---

## 17. Data Models (DTO Reference)

### Roles
- `admin` — full access
- `standard` — regular user
- `service_account` — API key auth, MFA exempt
- `mfa_exempt` — skip MFA enrollment
- `requires_password_change` — forced password reset

### ListfileDTO
| Field | Type | Description |
|-------|------|-------------|
| id | uuid | Listfile ID |
| file_type | string | `Wordlist` or `Rulefile` |
| name | string | Filename |
| size_in_bytes | uint64 | File size |
| lines | uint64 | Line count |
| available_for_use | bool | Ready for attacks |
| pending_delete | bool | Marked for deletion |
| created_by_user_id | uuid | Creator |
| associated_project_id | uuid\|null | Optional project |

### AttackDTO
| Field | Type |
|-------|------|
| id | uuid |
| hashlist_id | uuid |
| hashcat_params | HashcatParams |
| is_distributed | bool |
| progress_string | string |

### HashcatParams
| Field | Type |
|-------|------|
| attack_mode | uint8 (0,1,3,6,7) |
| hash_type | uint |
| mask | string |
| mask_increment | bool |
| mask_increment_min | uint |
| mask_increment_max | uint |
| mask_custom_charsets | []string |
| wordlist_filenames | []uuid |
| rules_filenames | []uuid |
| additional_args | []string |
| optimized_kernels | bool |
| slow_candidates | bool |
| enable_loopback | bool |
| skip | int64 |
| limit | int64 |

---

## 18. Example: Automated Listfile Upload

You can authenticate either with a **session cookie** (Method A) or a **service account API key** (Method B). Method B is preferred for long-running scripts since there's no session expiry.

### Option A: Session cookie

```bash
BASE="https://phatcrack.nibble.internal"

# 1. Login (session cookie saved to cookies.txt)
curl -c cookies.txt -X POST "$BASE/api/v1/auth/login/credentials" \
  -H 'Content-Type: application/json' \
  -d '{"username":"admin","password":"changeme"}'

# 2. Upload a wordlist
curl -b cookies.txt -X POST "$BASE/api/v1/listfiles/upload" \
  -F "file=@/path/to/rockyou.txt" \
  -F "file-type=Wordlist" \
  -F "file-name=rockyou.txt" \
  -F "file-line-count=$(wc -l < /path/to/rockyou.txt)"
```

### Option B: Service account API key (recommended for automation)

```bash
BASE="https://phatcrack.nibble.internal"
API_KEY="pk_..."  # obtained from admin/user/create-service-account

# Upload a wordlist — no login needed
curl -H "Authorization: Bearer $API_KEY" -X POST "$BASE/api/v1/listfiles/upload" \
  -F "file=@/path/to/rockyou.txt" \
  -F "file-type=Wordlist" \
  -F "file-name=rockyou.txt" \
  -F "file-line-count=$(wc -l < /path/to/rockyou.txt)"
```

Python (`requests`) with API key:

```python
import requests

BASE = "https://phatcrack.nibble.internal"
API_KEY = "pk_..."  # from admin/user/create-service-account
s = requests.Session()
s.verify = "/path/to/router-lan.crt"  # your LAN CA
s.headers.update({"Authorization": f"Bearer {API_KEY}"})

# Upload
with open("/path/to/wordlist.txt", "rb") as f:
    r = s.post(f"{BASE}/api/v1/listfiles/upload",
        files={"file": ("wordlist.txt", f)},
        data={
            "file-type": "Wordlist",
            "file-name": "wordlist.txt",
            "file-line-count": "123456",
        })
    print(r.status_code, r.json())
```

The uploaded listfile is automatically synced to connected agents (if `auto_sync_listfiles` is enabled) and becomes available for use in attacks.

---

## 19. Notes for Your Deployment

- **Domain:** `https://phatcrack.nibble.internal` (via router → mTLS → gateway on port 8448)
- **mTLS:** The router→gateway hop requires `router-proxy.crt`/`router-proxy.key`. Client→router uses the router's LAN certificate.
- **Images:** Built natively for arm64, published to `ghcr.io/voznyiarsen/phatcrack-arm64/{api,frontend,agent-server}:main`
- **State:** Postgres data + filerepo (uploads) on HDD under `${DATA_ROOT}/phatcrack/{db,filerepo}`
- **Default credentials:** `admin:changeme` (change on first login)
