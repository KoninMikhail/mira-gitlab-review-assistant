#!/bin/sh
set -eu

npm ci

if [ -n "${ROOT_WORKTREE_PATH:-}" ] && [ -f "$ROOT_WORKTREE_PATH/.env" ]; then
  cp "$ROOT_WORKTREE_PATH/.env" .env
fi

echo "Worktree setup complete"
