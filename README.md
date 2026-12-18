# Self-Host Soft-Machine

Run a complete **Soft-Machine** stack — PostgreSQL 18, the Soft-Machine Server (`softmac-hubd`), and the WebAssembly workspace client — on your own hardware or VPS using pre-built container images.

No Rust toolchain or source code access is required.

## Prerequisites

- Docker Engine 24+ and Docker Compose v2 (`docker compose`)
- Linux `x86_64` host (or macOS / `arm64` host with Rosetta / x86 emulation for the server image)
- For production internet access: a domain name + HTTPS reverse proxy (Caddy or Nginx)

## Quick Start (Local / Evaluation)

```sh
git clone https://github.com/Soft-Machine-io/self-host.git soft-machine
cd soft-machine
./setup.sh
docker compose up -d
```

Verify both services are healthy:

```sh
curl -fsS http://localhost:8081/healthz
curl -fsS http://localhost:8081/v1/server-info
```

Open **`http://localhost:8080/app`** in your browser and create your first account.

## Production Setup (Custom Domain + HTTPS)

1. Point two DNS records at your server:
   - `app.yourdomain.com` → Web client (port `8080`)
   - `server.yourdomain.com` → Soft-Machine Server (port `8081`)
2. Generate `.env` with your production origins:

```sh
./setup.sh \
  --server-url https://server.yourdomain.com \
  --web-url https://app.yourdomain.com \
  --name "Acme Soft-Machine"
```

3. Optionally add BYOK LLM keys (`OPENAI_API_KEY`, `ANTHROPIC_API_KEY`, `GEMINI_API_KEY`, etc.), voice (`SOFTMAC_OPENAI_API_KEY`), S3 storage, or OAuth provider credentials in `.env`.
4. Start the stack:

```sh
docker compose up -d
```

5. Terminate TLS in front of ports `8080` and `8081` (WebSockets are required for `/v1/spaces/*/ws`, `/v1/hosts/*/ws`, and terminal relays).

### Example: Caddy (Automatic HTTPS)

```caddyfile
app.yourdomain.com {
    reverse_proxy 127.0.0.1:8080
}

server.yourdomain.com {
    reverse_proxy 127.0.0.1:8081
}
```

### Example: Nginx

```nginx
server {
    listen 443 ssl http2;
    server_name server.yourdomain.com;

    location / {
        proxy_pass http://127.0.0.1:8081;
        proxy_http_version 1.1;
        proxy_set_header Upgrade $http_upgrade;
        proxy_set_header Connection "upgrade";
        proxy_set_header Host $host;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto $scheme;
        proxy_read_timeout 3600s;
    }
}
```

## Connect Clients & Enroll Machines

- **Web client:** Open `https://app.yourdomain.com/app` (or point the hosted web app at your server via `https://usl.sh/app?server=https://server.yourdomain.com`).
- **Native macOS / iOS app:** On the Sign In modal, choose **Connect to a self-hosted server…** and enter `https://server.yourdomain.com`.
- **Linux Host Daemon:** Your server hosts its own SHA-256-verified installer automatically:

```sh
curl -fsSL https://server.yourdomain.com/install.sh | sh
```

## Upgrading

```sh
docker compose pull
docker compose up -d
```

To pin a specific release instead of `latest`, set `SOFTMAC_IMAGE_TAG=v0.1.0` in `.env`.

## Backups & Key Custody

Back up three things regularly:

1. **PostgreSQL database:**
   ```sh
   docker compose exec -T postgres pg_dump -U "${POSTGRES_USER:-softmac}" "${POSTGRES_DB:-softmac}" > softmac-backup.sql
   ```
2. **Blob volume (`blobs_data`)** (unless using external S3/R2/MinIO storage).
3. **`SOFTMAC_VAULT_MASTER_KEY` in `.env`:** Store this securely offline. Losing or changing it will require users to reconnect saved OAuth/API-key integrations.
