ARG AI_PROFILE=L4_PROD
FROM python:3.11-slim

ARG AI_PROFILE
ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    SANAD_AI_PROFILE=${AI_PROFILE} \
    EGYPTIAN_DRUGS_SQLITE_PATH=/app/assets/data/egyptian_drugs_atc_fts.db

RUN apt-get update && apt-get install -y --no-install-recommends \
    curl \
    espeak-ng \
    ffmpeg \
    libsndfile1 \
    libgl1 \
    libglib2.0-0 \
    && rm -rf /var/lib/apt/lists/* \
    && groupadd --system sanad && useradd --system --gid sanad --create-home sanad

WORKDIR /app
COPY requirements-ai.txt requirements-ai-t4-defense.txt ./

RUN if [ "$AI_PROFILE" = "L4_PROD" ]; then \
        pip install --no-cache-dir -r requirements-ai.txt; \
    else \
        pip install --no-cache-dir -r requirements-ai-t4-defense.txt; \
    fi

COPY . .
RUN chown -R sanad:sanad /app

USER sanad
EXPOSE 8082

CMD ["uvicorn", "app.main:app", "--host", "0.0.0.0", "--port", "8082"]
