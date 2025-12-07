#!/usr/bin/env bash

# Quick installer for clip-manager

echo "BF6 Clip Manager – Installation"
echo "===================================="
echo

# Check for jq
if ! command -v jq &> /dev/null; then
  echo "⚠️ jq is not installed"
  echo "  Install with: brew install jq"
  echo
  read -p "Install jq now? (requires Homebrew) (y/n): " install_jq
  if [[ "$install_jq" =~ ^[Yy] ]]; then
    brew install jq
  else
    echo "Please install jq and run this script again"
    exit 1
  fi
fi

echo "✓ jq is installed"

# Check for LosslessCut
if ! [ -d "/Applications/LosslessCut.app" ]; then
  echo "⚠️ LosslessCut not found in /Applications"
  echo "  Download from: https://github.com/mifi/lossless-cut/releases"
  echo "  Or install with: brew install --cask losslesscut"
  echo
  read -p "Continue anyway? (y/n): " continue_anyway
  if [[ ! "$continue_anyway" =~ ^[Yy] ]]; then
    exit 1
  fi
else
  echo "✓ LosslessCut is installed"
fi

# Make script executable
chmod +x clip-manager.sh
echo "✓ Made clip-manager.sh executable"

echo
echo "✓ Installation complete!"
echo
echo "Next steps:"
echo "1. Download config.json from Google Drive (see script output for URL)"
echo "2. Place config.json in <git-root>/bf6-clip-manager/.clip-manager/"
echo "3. Download clips into <git-root>/bf6-clip-manager/working/{creator}/ folders"
echo "4. Run: ./clip-manager.sh"
echo
echo "See README.md for full documentation"
