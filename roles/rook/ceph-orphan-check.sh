#!/usr/bin/env bash

# ============================================================
# Ceph RBD Orphan Image Checker
#
# Identifies potentially orphaned RBD images by comparing:
#   - Ceph RBD images
#   - Kubernetes PersistentVolumes
#   - Kubernetes VolumeAttachments
#   - RBD watchers
#   - RBD snapshots
#
# READ-ONLY: Does not delete or modify anything.
#
# Usage:
#   ./ceph-orphan-check.sh
#   ./ceph-orphan-check.sh ceph-blockpool
# ============================================================

set -uo pipefail

POOL="${1:-ceph-blockpool}"
NAMESPACE="rook-ceph"
TOOLS_DEPLOYMENT="deploy/rook-ceph-tools"

TMPDIR_CHECK=$(mktemp -d)
trap 'rm -rf "$TMPDIR_CHECK"' EXIT

PV_FILE="$TMPDIR_CHECK/pvs.txt"
VA_FILE="$TMPDIR_CHECK/attachments.txt"
IMAGE_FILE="$TMPDIR_CHECK/images.txt"

echo
echo "============================================================"
echo "           CEPH RBD ORPHAN IMAGE CHECKER"
echo "============================================================"
echo
echo "Pool: $POOL"
echo "Namespace: $NAMESPACE"
echo

# ------------------------------------------------------------
# Check dependencies
# ------------------------------------------------------------

for cmd in kubectl grep awk; do
    if ! command -v "$cmd" >/dev/null 2>&1; then
        echo "ERROR: Required command missing: $cmd"
        exit 1
    fi
done

# ------------------------------------------------------------
# Check Kubernetes connectivity
# ------------------------------------------------------------

echo "[1/6] Checking Kubernetes connectivity..."

if ! kubectl cluster-info >/dev/null 2>&1; then
    echo "ERROR: Cannot connect to Kubernetes cluster."
    exit 1
fi

# ------------------------------------------------------------
# Retrieve PV volume handles
# ------------------------------------------------------------

echo "[2/6] Retrieving Kubernetes PVs..."

if ! kubectl get pv \
    -o jsonpath='{range .items[*]}{.spec.csi.volumeHandle}{"\n"}{end}' \
    > "$PV_FILE"; then
    echo "ERROR: Cannot retrieve PVs."
    exit 1
fi

# ------------------------------------------------------------
# Retrieve VolumeAttachments
# ------------------------------------------------------------

echo "[3/6] Retrieving VolumeAttachments..."

if ! kubectl get volumeattachments \
    -o yaml > "$VA_FILE"; then
    echo "ERROR: Cannot retrieve VolumeAttachments."
    exit 1
fi

# ------------------------------------------------------------
# Retrieve RBD images
# ------------------------------------------------------------

echo "[4/6] Retrieving Ceph RBD images..."

if ! kubectl -n "$NAMESPACE" exec "$TOOLS_DEPLOYMENT" -- \
    rbd ls "$POOL" > "$IMAGE_FILE"; then
    echo "ERROR: Cannot retrieve RBD images."
    exit 1
fi

TOTAL=$(wc -l < "$IMAGE_FILE")

echo "Found $TOTAL RBD images."
echo

# ------------------------------------------------------------
# Analyse images
# ------------------------------------------------------------

echo "[5/6] Analysing images..."
echo

ORPHANS=0
ACTIVE=0
ERRORS=0

echo "============================================================"
echo "                    ANALYSIS RESULTS"
echo "============================================================"

while IFS= read -r img; do

    [[ -z "$img" ]] && continue

    uuid="${img#csi-vol-}"

    echo
    echo "------------------------------------------------------------"
    echo "IMAGE: $img"
    echo "------------------------------------------------------------"

    # Check PV references using the complete CSI volume handle.
    if grep -Fq "$uuid" "$PV_FILE"; then

        echo "PV STATUS: REFERENCED"
        echo "RESULT: ACTIVE / MANAGED BY KUBERNETES"

        ACTIVE=$((ACTIVE + 1))
        continue
    fi

    echo "PV STATUS: NOT FOUND"

    # Check VolumeAttachment references.
    if grep -Fq "$uuid" "$VA_FILE"; then

        echo "VOLUMEATTACHMENT: FOUND"
        echo "RESULT: IN USE / INVESTIGATE"

        ACTIVE=$((ACTIVE + 1))
        continue
    fi

    echo "VOLUMEATTACHMENT: NOT FOUND"

    # Inspect image metadata and watchers.
    echo
    echo "RBD IMAGE INFORMATION:"

    if ! INFO=$(kubectl -n "$NAMESPACE" exec "$TOOLS_DEPLOYMENT" -- \
        rbd info "$POOL/$img" 2>&1); then

        echo "ERROR: Cannot inspect image."
        echo "$INFO"

        ERRORS=$((ERRORS + 1))
        continue
    fi

    echo "$INFO" | grep -E "rbd image|size|features" || true

    # Check watchers.
    STATUS=$(kubectl -n "$NAMESPACE" exec "$TOOLS_DEPLOYMENT" -- \
        rbd status "$POOL/$img" 2>&1)

    if [[ $? -ne 0 ]]; then
        echo "ERROR: Cannot retrieve watcher status."
        ERRORS=$((ERRORS + 1))
        continue
    fi

    if echo "$STATUS" | grep -q "Watchers: none"; then
        echo "WATCHERS: NONE"
    else
        echo "WATCHERS: PRESENT OR UNKNOWN"
        echo "$STATUS"

        ACTIVE=$((ACTIVE + 1))
        continue
    fi

    # Check snapshots.
    SNAPSHOTS=$(kubectl -n "$NAMESPACE" exec "$TOOLS_DEPLOYMENT" -- \
        rbd snap ls "$POOL/$img" 2>&1)

    if [[ $? -ne 0 ]]; then
        echo "ERROR: Cannot inspect snapshots."
        ERRORS=$((ERRORS + 1))
        continue
    fi

    if [[ -z "$SNAPSHOTS" || "$SNAPSHOTS" == *"No snapshots"* ]]; then
        echo "SNAPSHOTS: NONE"
    else
        echo "SNAPSHOTS:"
        echo "$SNAPSHOTS"
    fi

    # Candidate classification.
    echo
    echo "RESULT: POTENTIAL ORPHAN"
    echo "ACTION: MANUAL VERIFICATION REQUIRED"

    ORPHANS=$((ORPHANS + 1))

done < "$IMAGE_FILE"

# ------------------------------------------------------------
# Summary
# ------------------------------------------------------------

echo
echo "============================================================"
echo "                    FINAL SUMMARY"
echo "============================================================"

echo "RBD images checked:       $TOTAL"
echo "PV/attachment referenced: $ACTIVE"
echo "Potential orphans:        $ORPHANS"
echo "Inspection errors:        $ERRORS"

echo
echo "IMPORTANT:"
echo "Potential orphans are NOT confirmed safe to delete."
echo "Check historical PVs, PVCs, backups and CSI metadata."
echo "This script does not delete or modify any Ceph images."
echo
echo "============================================================"

echo "[6/6] Check completed."
