#!/usr/bin/env bash
set -euo pipefail
project_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$project_dir"
repository='vijay-1806/LogChain-Audit-Integrity'
gh auth status --hostname github.com >/dev/null 2>&1 || {
  echo 'Sign in first: gh auth login --hostname github.com --git-protocol https --web --scopes repo,workflow'
  exit 1
}
gh auth setup-git --hostname github.com
if [[ ! -d .git ]]; then git init -b main; fi
if [[ "$(git branch --show-current)" != 'main' ]]; then
  echo 'Publish from the prepared main branch. No remote changes made.'; exit 1
fi
git add .gitignore README.md ACCOUNT_SOURCE_GUIDE.md requirements-local.txt localchain contracts backend scripts tests docs .github
git diff --cached --check
if ! git diff --cached --quiet; then
  git -c user.name='Vijayaragavan G' -c user.email='256353609+vijay-1806@users.noreply.github.com' commit -m 'Build LogChain audit integrity platform with accounts and live log monitoring'
fi
if git remote get-url origin >/dev/null 2>&1; then
  remote_url="$(git remote get-url origin)"
  if [[ "$remote_url" != "https://github.com/$repository.git" && "$remote_url" != "https://github.com/$repository" ]]; then
    echo 'Origin points to another repository. No remote changes made.'; exit 1
  fi
  git push --set-upstream origin main
else
  gh repo create "$repository" --private --description 'Private blockchain audit-log integrity with accounts, live source forwarding and permanent tamper history' --source . --remote origin --push
fi
echo "Published: https://github.com/$repository"
