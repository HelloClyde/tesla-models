#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p clyde.models/bin
python3 generate.py
CGO_ENABLED=0 go build -trimpath -ldflags="-s -w" -o clyde.models/bin/model-merge merge.go
