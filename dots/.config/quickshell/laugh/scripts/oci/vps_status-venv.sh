#!/usr/bin/env bash
# Runs vps_status.py inside the shell's venv: signing OCI requests needs
# `cryptography`, which the system python does not carry.
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

source $(eval echo $ILLOGICAL_IMPULSE_VIRTUAL_ENV)/bin/activate
python3 "$SCRIPT_DIR/vps_status.py" "$@"
VPS_STATUS_EXIT_CODE=$?
deactivate

exit $VPS_STATUS_EXIT_CODE
