FROM ghcr.io/cirruslabs/flutter:3.24.3 AS web-build
ARG SANAD_WEB_LIVE_API=true
ARG SANAD_API_URL=/api/v1
WORKDIR /app
COPY pubspec.yaml analysis_options.yaml ./
RUN flutter pub get
COPY lib ./lib
COPY web ./web
RUN flutter build web --release -t lib/main_web.dart \
    --dart-define=SANAD_WEB_LIVE_API=${SANAD_WEB_LIVE_API} \
    --dart-define=SANAD_API_URL=${SANAD_API_URL}

FROM nginx:1.27-alpine
COPY nginx.conf /etc/nginx/conf.d/default.conf
COPY --from=web-build /app/build/web /usr/share/nginx/html
EXPOSE 80
CMD ["nginx", "-g", "daemon off;"]
