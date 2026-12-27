#!/bin/bash
set -euo pipefail

project_root="$(cd "$(dirname "$0")/.." && pwd)"
tools_dir="$(cd "$project_root/../.." && pwd)/tools"
postgres_dir="$tools_dir/postgres/18"
featureserv_version="1.3.1"
featureserv_dir="$tools_dir/pg_featureserv/$featureserv_version"
mkdir -p "$postgres_dir" "$(dirname "$featureserv_dir")"

if [[ "$(uname -s)/$(uname -m)" != "Darwin/arm64" ]]; then
    printf '%s\n' "这个安装脚本使用 Apple Silicon 版 macOS 工具包。" >&2
    exit 1
fi

stage="$(mktemp -d)"
mounted=false
cleanup() {
    if $mounted; then
        hdiutil detach "$stage/volume" >/dev/null || return
    fi
    rm -rf -- "$stage"
}
trap cleanup EXIT

if [[ ! -x "$postgres_dir/Postgres.app/Contents/Versions/18/bin/psql" ]]; then
    curl -fLsS --retry 2 --max-time 180 \
        https://github.com/PostgresApp/PostgresApp/releases/download/v2.9.7/Postgres-2.9.7-18.dmg \
        -o "$stage/postgres.dmg"
    mkdir "$stage/volume"
    hdiutil attach -nobrowse -readonly -mountpoint "$stage/volume" "$stage/postgres.dmg" >/dev/null
    mounted=true
    ditto "$stage/volume/Postgres.app" "$stage/Postgres.app"
    mv "$stage/Postgres.app" "$postgres_dir/"
    hdiutil detach "$stage/volume" >/dev/null
    mounted=false
fi

if [[ ! -x "$featureserv_dir/pg_featureserv" ]]; then
    curl -fLsS --retry 2 --max-time 60 \
        https://postgisftw.s3.amazonaws.com/pg_featureserv_latest_macos.zip \
        -o "$stage/pg_featureserv.zip"
    unzip -q "$stage/pg_featureserv.zip" -d "$stage/pg_featureserv"
    reported_version="$("$stage/pg_featureserv/pg_featureserv" --version 2>&1 || true)"
    if [[ "$reported_version" != "pg_featureserv $featureserv_version" ]]; then
        printf '%s\n' "下载包的版本与本项目需要的版本不同：$reported_version" >&2
        exit 1
    fi
    mv "$stage/pg_featureserv" "$featureserv_dir"
fi

"$postgres_dir/Postgres.app/Contents/Versions/18/bin/psql" --version
file "$featureserv_dir/pg_featureserv"
