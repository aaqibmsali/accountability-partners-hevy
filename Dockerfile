# Builds the Flutter web app and the server into one small image.
FROM ubuntu:24.04 AS build
RUN apt-get update && apt-get install -y --no-install-recommends \
    ca-certificates curl git unzip xz-utils
RUN git clone --depth 1 --branch 3.50.4 https://github.com/flutter/flutter.git /flutter
ENV PATH="/flutter/bin:$PATH"
RUN flutter config --no-analytics && flutter precache --web

COPY app/pubspec.* /src/app/
RUN cd /src/app && flutter pub get
COPY server/pubspec.* /src/server/
RUN cd /src/server && dart pub get

COPY app /src/app
RUN cd /src/app && flutter build web --release --no-web-resources-cdn
COPY server /src/server
RUN mkdir /out && cd /src/server \
    && dart compile exe bin/server.dart -o /out/server \
    && dart compile exe bin/fake_hevy.dart -o /out/fake_hevy

FROM ubuntu:24.04
RUN apt-get update && apt-get install -y --no-install-recommends ca-certificates \
    && rm -rf /var/lib/apt/lists/* \
    && useradd --system app
COPY --from=build /out /app
COPY --from=build /src/app/build/web /app/web
USER app
ENV WEB_DIR=/app/web PORT=8080
EXPOSE 8080
CMD ["/app/server"]
