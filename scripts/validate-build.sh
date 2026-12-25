#!/usr/bin/env bash

set -euo pipefail

component="${1:-all}"
tag="${2:-pr}"

case "$component" in
  apiserver | processor | gc | all) ;;
  *)
    echo "Usage: $0 [apiserver|processor|gc|all] [image-tag]" >&2
    exit 2
    ;;
esac

if [[ "$component" == "all" ]]; then
  components=(apiserver processor gc)
else
  components=("$component")
fi

container_tool="${CONTAINER_TOOL:-}"
if [[ -z "$container_tool" ]]; then
  if command -v docker >/dev/null 2>&1; then
    container_tool=docker
  elif command -v podman >/dev/null 2>&1; then
    container_tool=podman
  else
    echo "ERROR: docker or podman is required" >&2
    exit 1
  fi
fi

if ! command -v go >/dev/null 2>&1; then
  echo "ERROR: go is required for module verification" >&2
  exit 1
fi

go mod verify

for current in "${components[@]}"; do
  case "$current" in
    apiserver)
      dockerfile="docker/Dockerfile.apiserver.konflux"
      ;;
    processor)
      dockerfile="docker/Dockerfile.processor.konflux"
      ;;
    gc)
      dockerfile="docker/Dockerfile.gc.konflux"
      ;;
  esac

  image="batch-gateway-$current:$tag"

  echo "Building $image from $dockerfile"
  "$container_tool" build \
    --pull=true \
    --platform linux/amd64 \
    --file "$dockerfile" \
    --tag "$image" \
    .

  user="$("$container_tool" inspect --format '{{.Config.User}}' "$image")"
  if [[ "$user" != "1001:1001" ]]; then
    echo "ERROR: $image runs as '$user', expected '1001:1001'" >&2
    exit 1
  fi

  echo "Smoke testing $image with migrate --help"
  set +e
  smoke_output="$("$container_tool" run --rm "$image" migrate --help 2>&1)"
  smoke_status=$?
  set -e
  printf '%s\n' "$smoke_output"

  if [[ "$smoke_status" -eq 0 ]]; then
    echo "ERROR: migrate --help unexpectedly exited 0" >&2
    exit 1
  fi
  if ! grep -q 'Usage of migrate:' <<< "$smoke_output"; then
    echo "ERROR: $image did not print migrate usage" >&2
    exit 1
  fi
  if ! grep -q -- '-postgresql-url string' <<< "$smoke_output"; then
    echo "ERROR: $image did not print the PostgreSQL URL flag" >&2
    exit 1
  fi

  echo "PASS: $image built and started as UID/GID 1001:1001"
done
