#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p clyde.models/bin
python3 generate.py
CGO_ENABLED=0 GOOS=linux GOARCH=amd64 GOAMD64=v1 go build -trimpath -buildvcs=false -ldflags="-s -w" -o clyde.models/bin/model-merge merge.go download.go
