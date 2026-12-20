#!/usr/bin/env bash
set -euo pipefail

# AI Gallery — Single-command launcher for backend + frontend repos
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$ROOT_DIR"

BACKEND_DIR="ai-gallery-backend"
FRONTEND_DIR="ai-gallery-frontend"
BACKEND_REPO="${BACKEND_REPO:-https://github.com/dogukanozek/ai-gallery-backend.git}"
FRONTEND_REPO="${FRONTEND_REPO:-https://github.com/dogukanozek/ai-gallery-frontend.git}"

DO_UPDATE=0
DO_BUILD=0
DO_PROD=0
DO_DOWN=0
DO_RESET=0

usage() {
  cat <<'EOF'
Usage: ./start.sh [options]

Options:
  --update   Pull latest changes for backend and frontend repos
  --build    Rebuild Docker images before starting
  --prod     Start frontend with production Nginx profile (port 3000)
  --down     Stop all running services
  --reset    Stop services and remove Postgres/Redis volumes (fresh DB)
  -h, --help Show this help message
EOF
}

for arg in "$@"; do
  case "$arg" in
    --update) DO_UPDATE=1 ;;
    --build)  DO_BUILD=1 ;;
    --prod)   DO_PROD=1 ;;
    --down)   DO_DOWN=1 ;;
    --reset)  DO_RESET=1 ;;
    -h|--help) usage; exit 0 ;;
    *)
      echo "Unknown option: $arg" >&2
      usage
      exit 1
      ;;
  esac
done

check_dependencies() {
  if ! command -v git >/dev/null 2>&1; then
    echo "Error: git is not installed." >&2
    exit 1
  fi
  if ! command -v docker >/dev/null 2>&1; then
    echo "Error: docker is not installed. Please install Docker first." >&2
    exit 1
  fi
  if ! docker compose version >/dev/null 2>&1; then
    echo "Error: Docker Compose v2 ('docker compose') is not available." >&2
    exit 1
  fi
  if ! docker info >/dev/null 2>&1; then
    echo "Error: Docker daemon is not running. Start Docker and try again." >&2
    exit 1
  fi
}

sync_repo() {
  local dir="$1"
  local url="$2"
  if [ ! -d "$dir/.git" ]; then
    echo "Cloning $dir from $url ..."
    git clone "$url" "$dir"
  elif [ "$DO_UPDATE" -eq 1 ]; then
    echo "Updating $dir ..."
    git -C "$dir" pull --ff-only
  else
    echo "Found existing $dir (skipping clone; pass --update to pull)."
  fi
}

ensure_env() {
  local dir="$1"
  if [ ! -f "$dir/.env" ] && [ -f "$dir/.env.example" ]; then
    echo "Creating $dir/.env from .env.example ..."
    cp "$dir/.env.example" "$dir/.env"
  fi
}

wait_for_health() {
  local url="http://localhost:8000/api/health/"
  local max_tries=40
  local i=1
  echo -n "Waiting for backend health check"
  while [ "$i" -le "$max_tries" ]; do
    if command -v curl >/dev/null 2>&1 && curl -sf -m 2 "$url" >/dev/null 2>&1; then
      echo " OK!"
      return 0
    fi
    echo -n "."
    sleep 2
    i=$((i + 1))
  done
  echo ""
  echo "Warning: Backend did not respond at $url yet. Check logs with: docker compose logs -f backend"
}

check_dependencies

if [ "$DO_RESET" -eq 1 ]; then
  echo "Stopping AI Gallery services and deleting Postgres/Redis volumes ..."
  docker compose down -v
  exit 0
fi

if [ "$DO_DOWN" -eq 1 ]; then
  echo "Stopping AI Gallery services ..."
  docker compose down
  exit 0
fi

sync_repo "$BACKEND_DIR" "$BACKEND_REPO"
sync_repo "$FRONTEND_DIR" "$FRONTEND_REPO"

ensure_env "$BACKEND_DIR"
ensure_env "$FRONTEND_DIR"

COMPOSE_ARGS=()
if [ "$DO_PROD" -eq 1 ]; then
  COMPOSE_ARGS+=(--profile prod)
fi
COMPOSE_ARGS+=(up -d)
if [ "$DO_BUILD" -eq 1 ]; then
  COMPOSE_ARGS+=(--build)
fi

echo "Starting AI Gallery with: docker compose ${COMPOSE_ARGS[*]}"
docker compose "${COMPOSE_ARGS[@]}"

wait_for_health

echo ""
echo "AI Gallery is running!"
if [ "$DO_PROD" -eq 1 ]; then
  echo "  Web UI (Nginx): http://localhost:3000"
else
  echo "  Web UI (Dev):   http://localhost:5173"
fi
echo "  Backend API:    http://localhost:8000"
echo "  Health Check:   http://localhost:8000/api/health/"
echo ""
echo "Stop with: ./start.sh --down"
