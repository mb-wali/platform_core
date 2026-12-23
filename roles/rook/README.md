# Rook

Ceph cluster running on Kubernetes.

---

## Prerequisites

Each Kubernetes node participating in the Ceph cluster must have an additional dedicated disk available for Ceph storage.

### Disk Requirements

For each Ceph storage disk:

- **Minimum capacity:** 100 GB (for now)
- **Storage type:** SSD-backed storage; **NVMe preferred**
- **Dedicated disk:** The disk must be a separate block device and must not be part of the OS disk
- **Raw disk:** The disk must **not** be partitioned, formatted, or mounted
- **No existing data:** The disk must be empty and contain no data that needs to be preserved
- **Available to Rook:** The entire raw block device must be available for Rook/Ceph to use

### Example

The node should have a layout similar to:

```text
/dev/sda    → OS disk
/dev/sdb    → Dedicated Ceph disk (100 GB+, SSD/NVMe)
```

---

## Ceph Dashboard Access

The Rook-Ceph dashboard uses the following default credentials:

- **Username:** `admin`
- **Password:** Stored in the Kubernetes Secret `rook-ceph-dashboard-password`

Retrieve the dashboard password with:

```bash
kubectl -n rook-ceph get secret rook-ceph-dashboard-password \
  -o jsonpath="{['data']['password']}" | base64 --decode
```

---

# Integrating External CephFS with an Existing Rook Deployment

This role supports integrating an external CephFS filesystem into an existing Rook deployment.

For detailed instructions and configuration options, see the [External CephFS Integration Guide](roles/rook/external-CephFS.md).

### Configuration

To enable external CephFS integration, set the following variable in your defaults:

```yaml
rook_external_ceph_enabled: true
```

---

## Orphaned Ceph RBD Images

When using a Kubernetes StorageClass with the `Retain` reclaim policy, manually deleting a PersistentVolume (PV) and its associated PersistentVolumeClaim (PVC) does not automatically remove the underlying Ceph RBD image.

Over time, this can leave unused RBD images in the Ceph storage pool, consuming valuable storage space.

To identify potentially orphaned images and verify whether they are still referenced or in use, run the following audit script:

[./ceph-orphan-check.sh](ceph-orphan-check.sh)

The script:
- Compares Ceph RBD images against Kubernetes PVs.
- Checks Kubernetes VolumeAttachments.
- Checks for active RBD watchers.
- Checks for existing snapshots.
- Identifies potential orphaned images.
- Generates a separate list of deletion commands for manual review.

**Note:** The script is read-only and does not delete any images. Always verify that an image is no longer needed before executing any deletion command.
