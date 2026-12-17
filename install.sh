#!/bin/bash
set -e

DOTFILES_DIR="$(cd "$(dirname "$0")" && pwd)"

required_tools=(nvim starship git delta fzf rg bat)
if [ -z "${DOTFILES_SANDBOX:-}" ]; then
  required_tools+=(docker sbx jq)
fi

missing=()
for tool in "${required_tools[@]}"; do
  if ! command -v "$tool" &>/dev/null; then
    missing+=("$tool")
  fi
done

if [ "${#missing[@]}" -gt 0 ]; then
  echo "Missing required tools: ${missing[*]}"
  echo "Install them with: brew bundle install --file=\"$DOTFILES_DIR/Brewfile\""
  exit 1
fi

files=(
  .gitconfig
  .alias
  .zshrc
  .config/nvim
  .config/starship.toml
  .config/zellij
  .copilot/copilot-instructions.md
  .copilot/lsp-config.json
)

if [ -z "${DOTFILES_SANDBOX:-}" ]; then
  files+=(.sbx-helpers.sh .sbxenv.yaml)
fi

mkdir -p "$HOME/.config"

for file in "${files[@]}"; do
  target="$HOME/$file"
  source="$DOTFILES_DIR/$file"

  if [ ! -e "$source" ]; then
    echo "Skipping $file (not found in dotfiles)"
    continue
  fi

  if [ -L "$target" ]; then
    unlink "$target"
  elif [ -e "$target" ]; then
    mv "$target" "$target.bak"
  fi

  mkdir -p "$(dirname "$target")"
  ln -s "$source" "$target"
  echo "Linked $file"
done

# We special case this one as .gitignore is the ignore file for the dotfiles repo
# and we want another one that will be used globally
if [ -e "$HOME/.gitignore" ] && [ ! -L "$HOME/.gitignore" ]; then
  mv "$HOME/.gitignore" "$HOME/.gitignore.bak"
fi
ln -sfn "$DOTFILES_DIR/.gitignore_global" "$HOME/.gitignore"
echo "Linked .gitignore_global"

echo "Installing nvim plugins (headless)..."
lockfile="$DOTFILES_DIR/.config/nvim/lazy-lock.json"
cp "$lockfile" "$lockfile.orig"
nvim --headless +qa
mv "$lockfile.orig" "$lockfile"
nvim --headless "+Lazy! restore" +qa

echo "Dotfiles installed."
