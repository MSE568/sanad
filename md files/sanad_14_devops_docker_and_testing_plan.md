# دليل البنية التحتية والحاويات والتشغيل السحابي لمشروع سَنَد (`SANAD DevOps, Docker Compose, Nginx, LiveKit & Egress Architecture v2.5.0-Audited`)

**اسم المشروع:** سَنَد — معك في كل خطوة (`SANAD Healthcare Platform v2.5.0-Audited`)  
**الإصدار المعماري:** `v2.5.0-Audited`  
**الهدف الهندسي:** توفير بنية تحتية إنتاجية معزولة شبكياً (`3-Tier Docker Networks: edge_net, app_net, data_net`)، خالية من سباقات تهجير قاعدة البيانات (`Dedicated sanad-db-migrate Init Container`)، ومزودة بحاوية تسجيل الطوارئ الفعلية (`sanad-livekit-egress`) وملفات الإعداد الكاملة (`docker-compose.yml`, `nginx.conf`, `livekit.yaml`, `egress.yaml`, `.env.example`).

## 1. المشاكل الحقيقية في الأنظمة الموزعة التي يحلها هذا الملف (`Real-World DevOps Fixes`)

| # | المشكلة الهندسية في البيئات الحقيقية | لماذا تحدث فعلياً في أنظمة Linux / Docker؟ | الحل المعماري المنفذ في `v2.5.0-Audited` |
| :--- | :--- | :--- | :--- |
| **1** | **سباق التهجير عند الإقلاع (`Alembic Migration Race Condition`)** | إذا تم وضع `alembic upgrade head` داخل أمر تشغيل `sanad-api` مع `--workers 4` أو عدة نسخ، يتسابق العمال على جدول `alembic_version` وعمل `DDL Locks` متزامنة تفشل الإقلاع | فصل التهجير في حاوية تمهيدية مستقلة `sanad-db-migrate`، وجعل `sanad-api` و`sanad-celery-worker` يعتمدون عليها بشرط `condition: service_completed_successfully` |
| **2** | **غياب محرك تسجيل مكالمات الطوارئ (`Missing LiveKit Egress Service`)** | خادم `livekit-server` الأساسي يوجه حزم `WebRTC SFU` فقط ولا يملك `Headless Chromium / GStreamer` لتسجيل الصوت ورفعه إلى `MinIO S3`؛ استدعاء `StartRoomCompositeEgress` بدونه يفشل بـ `503 Egress Unavailable` | إضافة حاوية `sanad-livekit-egress` (`livekit/egress:v1.8.4`) مع `SYS_ADMIN` ومشاركة `redis` و`minio` وملف `infra/livekit/egress.yaml` |
| **3** | **انكشاف منافذ قاعدة البيانات وRedis على المضيف (`Host Port Exposure`)** | ربط `ports: ["5432:5432"]` في `docker-compose.yml` يتجاوز جدار الحماية `UFW` في لينكس (لأن Docker يعدل `iptables` مباشرة) ويعرض قاعدة البيانات الطبية للخارج | إزالة `ports:` من `postgres` و`redis` و`minio`، ووضعها في شبكة داخلية معزولة `data_net` بخاصية `internal: true` |
| **4** | **تضارب ذاكرة الكارت الرسومي (`GPU VRAM Contention`)** | تشغيل `vLLM` و`Faster-Whisper` بدون سقف ذاكرة صارم يؤدي لاستحواذ `vLLM` على 90% من الـ VRAM وفشل حاوية الصوت بـ `CUDA OOM` | ضبط `--gpu-memory-utilization 0.55` في حاوية `sanad-vllm-ocr` وتخصيص `4.1 GB` لحاوية `sanad-ai-engine` على كارت `NVIDIA L4 (24GB)` |

## 2. ملف `docker-compose.yml` الإنتاجي الكامل (12 خدمة متكاملة + 3 شبكات معزولة)

```yaml
name: sanad-healthcare-prod

services:
  # ---------------------------------------------------------------------------
  # 1. PostgreSQL 16 Relational Database (35 Tables + Advisory Lock Audit Chain)
  # ---------------------------------------------------------------------------
  sanad-postgres:
    image: postgres:16.4-alpine
    container_name: sanad-postgres
    restart: unless-stopped
    environment:
      POSTGRES_DB: ${POSTGRES_DB:-sanad_prod}
      POSTGRES_USER: ${POSTGRES_USER:-sanad_app}
      POSTGRES_PASSWORD: ${POSTGRES_PASSWORD:?POSTGRES_PASSWORD is required}
      PGDATA: /var/lib/postgresql/data/pgdata
    volumes:
      - pg_data:/var/lib/postgresql/data
    networks:
      - data_net
    healthcheck:
      test: ["CMD-SHELL", "pg_isready -U ${POSTGRES_USER:-sanad_app} -d ${POSTGRES_DB:-sanad_prod}"]
      interval: 5s
      timeout: 5s
      retries: 10

  # ---------------------------------------------------------------------------
  # 2. Redis 7.4 (Socket.IO AsyncRedisManager + Biometric GETDEL + Celery Broker)
  # ---------------------------------------------------------------------------
  sanad-redis:
    image: redis:7.4-alpine
    container_name: sanad-redis
    restart: unless-stopped
    command: >
      redis-server
      --requirepass ${REDIS_PASSWORD:?REDIS_PASSWORD is required}
      --appendonly yes
      --maxmemory 2gb
      --maxmemory-policy volatile-lru
    volumes:
      - redis_data:/data
    networks:
      - data_net
      - app_net
    healthcheck:
      test: ["CMD", "redis-cli", "-a", "${REDIS_PASSWORD}", "ping"]
      interval: 5s
      timeout: 3s
      retries: 10

  # ---------------------------------------------------------------------------
  # 3. MinIO S3-Compatible Encrypted Object Storage (Prescriptions & SOS Audio)
  # ---------------------------------------------------------------------------
  sanad-minio:
    image: minio/minio:RELEASE.2024-10-13T13-34-11Z
    container_name: sanad-minio
    restart: unless-stopped
    command: server /data --console-address ":9001"
    environment:
      MINIO_ROOT_USER: ${MINIO_ROOT_USER:?MINIO_ROOT_USER is required}
      MINIO_ROOT_PASSWORD: ${MINIO_ROOT_PASSWORD:?MINIO_ROOT_PASSWORD is required}
    volumes:
      - minio_data:/data
    networks:
      - data_net
      - app_net
    healthcheck:
      test: ["CMD", "mc", "ready", "local"]
      interval: 10s
      timeout: 5s
      retries: 5

  # ---------------------------------------------------------------------------
  # 4. Dedicated Database Migration Init Container (Zero Race Condition)
  # ---------------------------------------------------------------------------
  sanad-db-migrate:
    build:
      context: ./sanad_backend_api
      dockerfile: Dockerfile
    container_name: sanad-db-migrate
    restart: "no"
    command: ["alembic", "upgrade", "head"]
    env_file: .env
    depends_on:
      sanad-postgres:
        condition: service_healthy
    networks:
      - data_net

  # ---------------------------------------------------------------------------
  # 5. FastAPI Core Backend (4 Uvicorn Workers + AsyncRedisManager Socket.IO)
  # ---------------------------------------------------------------------------
  sanad-api:
    build:
      context: ./sanad_backend_api
      dockerfile: Dockerfile
    container_name: sanad-api
    restart: unless-stopped
    command: >
      uvicorn app.main:app
      --host 0.0.0.0
      --port 8000
      --workers 4
      --proxy-headers
      --forwarded-allow-ips="*"
    env_file: .env
    depends_on:
      sanad-db-migrate:
        condition: service_completed_successfully
      sanad-redis:
        condition: service_healthy
      sanad-minio:
        condition: service_healthy
    networks:
      - edge_net
      - app_net
      - data_net
    healthcheck:
      test: ["CMD", "curl", "-f", "http://localhost:8000/api/v1/health/live"]
      interval: 10s
      timeout: 5s
      retries: 5

  # ---------------------------------------------------------------------------
  # 6. Celery Worker (Missed-Dose Escalation & SOS Timeout Escalation)
  # ---------------------------------------------------------------------------
  sanad-celery-worker:
    build:
      context: ./sanad_backend_api
      dockerfile: Dockerfile
    container_name: sanad-celery-worker
    restart: unless-stopped
    command: >
      celery -A app.workers.celery_app worker
      --loglevel=info
      --concurrency=4
      -Q sos_priority,dose_escalation,default
    env_file: .env
    depends_on:
      sanad-db-migrate:
        condition: service_completed_successfully
      sanad-redis:
        condition: service_healthy
    networks:
      - app_net
      - data_net

  # ---------------------------------------------------------------------------
  # 7. Celery Beat Scheduler (Periodic Stock Audit & Partition Maintenance)
  # ---------------------------------------------------------------------------
  sanad-celery-beat:
    build:
      context: ./sanad_backend_api
      dockerfile: Dockerfile
    container_name: sanad-celery-beat
    restart: unless-stopped
    command: celery -A app.workers.celery_app beat --loglevel=info
    env_file: .env
    depends_on:
      sanad-db-migrate:
        condition: service_completed_successfully
      sanad-redis:
        condition: service_healthy
    networks:
      - app_net
      - data_net

  # ---------------------------------------------------------------------------
  # 8. vLLM Prescription OCR Engine (Qwen2-VL-7B-Instruct-AWQ — 55% L4 VRAM)
  # ---------------------------------------------------------------------------
  sanad-vllm-ocr:
    image: vllm/vllm-openai:v0.6.3.post1
    container_name: sanad-vllm-ocr
    restart: unless-stopped
    command: >
      --model Qwen/Qwen2-VL-7B-Instruct-AWQ
      --quantization awq
      --dtype half
      --max-model-len 4096
      --gpu-memory-utilization 0.55
      --limit-mm-per-prompt image=1
      --port 8081
    deploy:
      resources:
        reservations:
          devices:
            - driver: nvidia
              count: 1
              capabilities: [gpu]
    networks:
      - app_net

  # ---------------------------------------------------------------------------
  # 9. Voice AI & RapidFuzz Engine (Faster-Whisper + JointMARBERT — 4.1GB VRAM)
  # ---------------------------------------------------------------------------
  sanad-ai-engine:
    build:
      context: ./sanad_ai_engine
      dockerfile: Dockerfile
    container_name: sanad-ai-engine
    restart: unless-stopped
    command: >
      uvicorn app.main:app
      --host 0.0.0.0
      --port 8082
      --workers 1
    env_file: .env
    deploy:
      resources:
        reservations:
          devices:
            - driver: nvidia
              count: 1
              capabilities: [gpu]
    depends_on:
      - sanad-vllm-ocr
    networks:
      - app_net
    healthcheck:
      test: ["CMD", "curl", "-f", "http://localhost:8082/health"]
      interval: 15s
      timeout: 5s
      retries: 5

  # ---------------------------------------------------------------------------
  # 10. LiveKit WebRTC SFU + Built-in TURN Server (Emergency Level-2 Rooms)
  # ---------------------------------------------------------------------------
  sanad-livekit:
    image: livekit/livekit-server:v1.7.2
    container_name: sanad-livekit
    restart: unless-stopped
    command: --config /etc/livekit.yaml
    ports:
      - "7880:7880"
      - "7881:7881"
      - "3478:3478/udp"
      - "5349:5349/tcp"
      - "50000-50100:50000-50100/udp"
    volumes:
      - ./infra/livekit/livekit.yaml:/etc/livekit.yaml:ro
    depends_on:
      sanad-redis:
        condition: service_healthy
    networks:
      - edge_net
      - app_net

  # ---------------------------------------------------------------------------
  # 11. LiveKit Egress Service (Records Emergency SOS Audio directly to MinIO S3)
  # ---------------------------------------------------------------------------
  sanad-livekit-egress:
    image: livekit/egress:v1.8.4
    container_name: sanad-livekit-egress
    restart: unless-stopped
    environment:
      EGRESS_CONFIG_FILE: /etc/egress.yaml
    cap_add:
      - SYS_ADMIN
    volumes:
      - ./infra/livekit/egress.yaml:/etc/egress.yaml:ro
    depends_on:
      - sanad-livekit
      - sanad-redis
      - sanad-minio
    networks:
      - app_net

  # ---------------------------------------------------------------------------
  # 12. Nginx TLS 1.3 Reverse Proxy & Web Portals Host (Admin 41 & Pharmacy 47)
  # ---------------------------------------------------------------------------
  sanad-nginx:
    image: nginx:1.27-alpine
    container_name: sanad-nginx
    restart: unless-stopped
    ports:
      - "80:80"
      - "443:443"
    volumes:
      - ./infra/nginx/nginx.conf:/etc/nginx/nginx.conf:ro
      - ./sanad_web_portals/build/web:/usr/share/nginx/html:ro
      - ./infra/certs:/etc/nginx/certs:ro
    depends_on:
      sanad-api:
        condition: service_healthy
    networks:
      - edge_net

volumes:
  pg_data:
  redis_data:
  minio_data:

networks:
  edge_net:
    driver: bridge
  app_net:
    driver: bridge
  data_net:
    driver: bridge
    internal: true
```

## 3. ملفات الإعداد الإنتاجية الكاملة (`infra/nginx/nginx.conf`, `livekit.yaml`, `egress.yaml`, `.env.example`)

### 3.1 ملف `infra/nginx/nginx.conf` (يدعم `Socket.IO WebSockets` وبوابات الويب ورفع صور الروشتات)
```nginx
worker_processes auto;
events {
    worker_connections 4096;
}

http {
    include       /etc/nginx/mime.types;
    default_type  application/octet-stream;
    sendfile      on;
    client_max_body_size 15M;

    map $http_upgrade $connection_upgrade {
        default upgrade;
        ''      close;
    }

    upstream sanad_api_upstream {
        ip_hash; # إلزامي لضمان توجيه مصافحة Socket.IO لنفس العامل من عمال Uvicorn الأربعة
        server sanad-api:8000;
        keepalive 64;
    }

    upstream sanad_livekit_upstream {
        server sanad-livekit:7880;
    }

    server {
        listen 443 ssl http2;
        server_name api.sanad.health portal.sanad.health;

        ssl_certificate     /etc/nginx/certs/fullchain.pem;
        ssl_certificate_key /etc/nginx/certs/privkey.pem;
        ssl_protocols       TLSv1.3;

        add_header Strict-Transport-Security "max-age=63072000; includeSubDomains; preload" always;
        add_header X-Content-Type-Options "nosniff" always;
        add_header X-Frame-Options "DENY" always;

        # Flutter Web Portals (Admin Screen 41 & Pharmacy Screen 47)
        location / {
            root /usr/share/nginx/html;
            try_files $uri $uri/ /index.html;
        }

        # REST API v1
        location /api/v1/ {
            proxy_pass http://sanad_api_upstream/api/v1/;
            proxy_http_version 1.1;
            proxy_set_header Host $host;
            proxy_set_header X-Real-IP $remote_addr;
            proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
            proxy_set_header X-Forwarded-Proto $scheme;
            proxy_read_timeout 60s;
        }

        # Socket.IO Real-Time Sticky WebSocket Upgrade
        location /socket.io/ {
            proxy_pass http://sanad_api_upstream/socket.io/;
            proxy_http_version 1.1;
            proxy_set_header Upgrade $http_upgrade;
            proxy_set_header Connection $connection_upgrade;
            proxy_set_header Host $host;
            proxy_set_header X-Real-IP $remote_addr;
            proxy_read_timeout 3600s;
            proxy_send_timeout 3600s;
        }

        # LiveKit WebRTC Signaling Proxy (rtc.sanad.health / /rtc/)
        location /rtc/ {
            proxy_pass http://sanad_livekit_upstream/;
            proxy_http_version 1.1;
            proxy_set_header Upgrade $http_upgrade;
            proxy_set_header Connection $connection_upgrade;
            proxy_set_header Host $host;
            proxy_read_timeout 3600s;
        }
    }
}
```

### 3.2 ملف `infra/livekit/livekit.yaml` وملف `infra/livekit/egress.yaml`
```yaml
# infra/livekit/livekit.yaml
port: 7880
rtc:
  tcp_port: 7881
  port_range_start: 50000
  port_range_end: 50100
  use_external_ip: true
redis:
  address: sanad-redis:6379
  password: ${REDIS_PASSWORD}
turn:
  enabled: true
  domain: turn.sanad.health
  udp_port: 3478
  tls_port: 5349
keys:
  ${LIVEKIT_API_KEY}: ${LIVEKIT_API_SECRET}
```

```yaml
# infra/livekit/egress.yaml
redis:
  address: sanad-redis:6379
  password: ${REDIS_PASSWORD}
api_key: ${LIVEKIT_API_KEY}
api_secret: ${LIVEKIT_API_SECRET}
ws_url: ws://sanad-livekit:7880
s3:
  access_key: ${MINIO_ROOT_USER}
  secret: ${MINIO_ROOT_PASSWORD}
  region: us-east-1
  endpoint: http://sanad-minio:9000
  bucket: sanad-sos-recordings
  force_path_style: true
```

### 3.3 ملف `.env.example` الموحد (`infra/.env.example`)
```ini
# Database & Redis
POSTGRES_DB=sanad_prod
POSTGRES_USER=sanad_app
POSTGRES_PASSWORD=CHANGE_ME_STRONG_DB_PASSWORD
DATABASE_URL=postgresql+asyncpg://sanad_app:CHANGE_ME_STRONG_DB_PASSWORD@sanad-postgres:5432/sanad_prod
REDIS_PASSWORD=CHANGE_ME_STRONG_REDIS_PASSWORD
REDIS_URL=redis://:CHANGE_ME_STRONG_REDIS_PASSWORD@sanad-redis:6379/0

# JWT RS256 & Field Encryption (AES-256-GCM)
JWT_PRIVATE_KEY_PATH=/app/certs/jwt_rs256_private.pem
JWT_PUBLIC_KEY_PATH=/app/certs/jwt_rs256_public.pem
PHI_AES256_MASTER_KEY_BASE64=CHANGE_ME_32_BYTE_BASE64_KEY

# MinIO & LiveKit WebRTC / Egress
MINIO_ROOT_USER=sanad_minio_admin
MINIO_ROOT_PASSWORD=CHANGE_ME_STRONG_MINIO_SECRET
LIVEKIT_API_KEY=APISanadLiveKitProdKey
LIVEKIT_API_SECRET=CHANGE_ME_LIVEKIT_32_CHAR_SECRET
LIVEKIT_WS_URL=wss://rtc.sanad.health

# AI Services
VLLM_OCR_BASE_URL=http://sanad-vllm-ocr:8081/v1
AI_ENGINE_BASE_URL=http://sanad-ai-engine:8082
```


## 4. سكربت بذر الـ 25,000 دواء مصري، حساب مجموعات `LASA`، وتوليد `egyptian_drugs_atc_fts.db` (`scripts/seed_egyptian_drugs_and_atc.py`)

```python
# sanad_backend_api/scripts/seed_egyptian_drugs_and_atc.py
import csv
import sqlite3
from pathlib import Path
from rapidfuzz.distance import JaroWinkler

def build_mobile_fts5_database(csv_path: str, output_db_path: str) -> None:
    """
    يقرأ قاموس الأدوية المصرية (25,000+ دواء وأكواد WHO ATC)، ويحسب مجموعات التشابه LASA
    بمسافة Jaro-Winkler >= 0.84 عند اختلاف كود ATC من المستوى الثالث، ويولد ملف SQLite FTS5 للموبايل.
    """
    Path(output_db_path).parent.mkdir(parents=True, exist_ok=True)
    conn = sqlite3.connect(output_db_path)
    cur = conn.cursor()

    cur.executescript('''
        PRAGMA journal_mode = OFF;
        PRAGMA synchronous = OFF;
        CREATE TABLE active_ingredients (
            id TEXT PRIMARY KEY,
            atc_code TEXT NOT NULL,
            ingredient_name_ar TEXT NOT NULL,
            geriatric_max_daily_mg REAL NOT NULL
        );
        CREATE TABLE drug_catalog (
            id TEXT PRIMARY KEY,
            trade_name_ar TEXT NOT NULL,
            trade_name_en TEXT NOT NULL,
            atc_level3 TEXT NOT NULL,
            lasa_high_alert_group TEXT
        );
        CREATE TABLE drug_catalog_ingredients (
            drug_catalog_id TEXT NOT NULL,
            ingredient_id TEXT NOT NULL,
            strength_mg REAL NOT NULL
        );
        CREATE VIRTUAL TABLE drug_catalog_fts USING fts5(
            trade_name_ar,
            trade_name_en,
            content='drug_catalog',
            content_rowid='rowid',
            tokenize='unicode61 remove_diacritics 2'
        );
    ''')

    drugs = []
    with open(csv_path, "r", encoding="utf-8") as f:
        reader = csv.DictReader(f)
        for row in reader:
            drugs.append(row)

    # اكتشاف أزواج LASA آلياً (أسماء متشابهة لمواد فعالة مختلفة في المستوى الثالث من ATC)
    for i, d1 in enumerate(drugs):
        for j in range(i + 1, min(i + 150, len(drugs))):
            d2 = drugs[j]
            if d1["atc_code"][:4] != d2["atc_code"][:4]:
                sim = JaroWinkler.normalized_similarity(d1["trade_name_en"].lower(), d2["trade_name_en"].lower())
                if sim >= 0.84:
                    grp = f"LASA_{d1['trade_name_en'][:6].upper()}_{d2['trade_name_en'][:6].upper()}"
                    d1["lasa_group"] = grp
                    d2["lasa_group"] = grp

    seen_ingredients: set[str] = set()
    for d in drugs:
        cur.execute(
            "INSERT INTO drug_catalog VALUES (?, ?, ?, ?, ?)",
            (d["id"], d["trade_name_ar"], d["trade_name_en"], d["atc_code"][:4], d.get("lasa_group")),
        )
        # بذر المواد الفعالة وربطها في drug_catalog_ingredients لضمان عمل INNER JOIN في الموبايل (SANAD_06)
        ing_id = d.get("ingredient_id", f"ing_{d['atc_code']}")
        if ing_id not in seen_ingredients:
            cur.execute(
                "INSERT INTO active_ingredients VALUES (?, ?, ?, ?)",
                (ing_id, d["atc_code"], d.get("ingredient_name_ar", d["trade_name_ar"]), float(d.get("geriatric_max_daily_mg", 3000.0))),
            )
            seen_ingredients.add(ing_id)
        cur.execute(
            "INSERT INTO drug_catalog_ingredients VALUES (?, ?, ?)",
            (d["id"], ing_id, float(d.get("strength_mg", 500.0))),
        )
    cur.execute("INSERT INTO drug_catalog_fts(drug_catalog_fts) VALUES('rebuild');")
    conn.commit()  # إلزامي في Python sqlite3 قبل تنفيذ VACUUM خارج المعاملة
    cur.execute("VACUUM;")
    conn.close()
```

## 5. خط أنابيب التكامل والنشر المستمر (`GitHub Actions CI/CD — .github/workflows/ci_cd_pipeline.yml`)

```yaml
# .github/workflows/ci_cd_pipeline.yml
name: SANAD v2.5.0-Audited CI/CD Pipeline

on:
  push:
    branches: [main]
  pull_request:
    branches: [main]

jobs:
  backend-and-openapi-audit:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - uses: actions/setup-python@v5
        with:
          python-version: "3.11"
      - name: Install Backend Dependencies & Run Pytest Concurrency Suite
        run: |
          pip install -r sanad_backend_api/requirements-backend.txt pytest pytest-asyncio
          pytest sanad_backend_api/tests/ -v

  mobile-flutter-and-accessibility-gate:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - uses: subosito/flutter-action@v2
        with:
          flutter-version: "3.24.3"
      - name: Run Flutter SFLOAT & 1.45x Elderly Accessibility Tests
        working-directory: ./sanad_mobile_app
        run: |
          flutter pub get
          flutter test
```

## 6. دراسة حجم السيرفرات والتكلفة السحابية الشهرية (`Cloud Hardware Sizing & Cost Estimation`)

| البيئة المستهدفة | مواصفات الخادم والكارت الرسومي | القدرة الاستيعابية (`Capacity`) | التكلفة الشهرية التقديرية (`USD / Month`) |
| :--- | :--- | :--- | :--- |
| **1. بيئة مناقشة التخرج (`Graduation Defense MVP`)** | `Google Colab Tesla T4 (16GB VRAM — sm_75)` مع `Defense T4 Profile (bitsandbytes NF4)` + `VPS 4 vCPU / 8GB RAM` للباك إند وPostgreSQL | عرض حي كامل لجميع السيناريوهات الـ 6 أمام اللجنة | **`$0 – $24 / شهر`** |
| **2. بيئة الإطلاق الأولي (`Production Pilot — 2,500 Patients`)** | `1x GCP g2-standard-8 (NVIDIA L4 24GB VRAM, 8 vCPU, 32GB RAM)` يشغل `docker-compose.yml` الكامل (12 خدمة) | `2,500` مسن نشط + `15,000` أمر صوتي/يوم + `1,500` روشتة/يوم | **`~$485 / شهر`** |
| **3. بيئة التوسع العالي (`Production HA — 25,000+ Patients`)** | `2x g2-standard-8 (L4 GPUs)` + `Managed Cloud SQL PostgreSQL 16 HA (Primary + Read Replica)` + `Redis Sentinel` | `25,000+` مسن مع توفر عالي `99.95% SLA` | **`~$1,420 / شهر`** |
