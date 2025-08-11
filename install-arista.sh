#!/bin/bash
set -e

if [ $# -lt 1 ]; then
    echo "Usage: $0 <yang_root_directory>"
    exit 1
fi

YANG_DIR="$1"

echo "Installing YANG modules from: $YANG_DIR"

# Get all .yang files recursively and skip those containing "submodule"
FILES=$(find "$YANG_DIR" -type f -name "*.yang" | while read -r f; do
    if ! grep -q '^submodule ' "$f"; then
        echo "$f"
    fi
done)

REMAINING_FILES=($FILES)

while [ ${#REMAINING_FILES[@]} -gt 0 ]; do
    CHANGES=0
    for FILE in "${REMAINING_FILES[@]}"; do
        if sysrepoctl -i "$FILE" -s "$YANG_DIR" 2>/tmp/sr_err; then
            echo "✅ Installed: $(basename "$FILE")"
            CHANGES=1
        else
            ERR=$(< /tmp/sr_err)
            if [[ "$ERR" == *"Import"* ]] || [[ "$ERR" == *"not found"* ]]; then
                continue # dependency missing, try later
            else
                echo "❌ Failed: $(basename "$FILE")"
                echo "$ERR"
                exit 1
            fi
        fi
    done

    # Update remaining list
    REMAINING_FILES=($(for f in "${REMAINING_FILES[@]}"; do
        MOD_NAME=$(grep -m1 '^module ' "$f" | awk '{print $2}')
        if [ -n "$MOD_NAME" ] && ! sysrepoctl -l | awk '{print $1}' | grep -qx "$MOD_NAME"; then
            echo "$f"
        fi
    done))

    if [ $CHANGES -eq 0 ]; then
        echo "⚠ Could not install remaining modules due to unresolved dependencies."
        echo "Remaining files: ${REMAINING_FILES[@]}"
        exit 1
    fi
done

