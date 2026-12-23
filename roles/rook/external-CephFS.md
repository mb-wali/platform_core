markdown

# Integrating External CephFS with Existing Rook Deployment

## 1. Overview

This guide describes how to connect an external CephFS filesystem to an existing Kubernetes cluster running Rook Ceph.

The goal is to reuse the existing Rook-managed CephFS CSI driver to mount an existing directory from an external Ceph cluster into application pods.

**No additional CSI driver or Rook installation is required.**

### Architecture

- Existing Rook installation manages the internal Ceph cluster.
- Existing CephFS CSI driver handles internal and external CephFS connections.
- External Ceph credentials are stored in a Kubernetes Secret.
- A static PersistentVolume (PV) references the external CephFS directory.
- Applications consume the storage through a PersistentVolumeClaim (PVC).

## 2. Prerequisites

Before starting, ensure:

- Rook and Ceph CSI are installed and operational.
- The CephFS CSI driver is available.
- All Kubernetes worker nodes can reach the external Ceph MON and OSD networks.
- A CephX client exists on the external Ceph cluster.
- The CephX client has permissions to access the required filesystem directory.
- The external CephFS filesystem and directory already exist.

### External Ceph Configuration

| Parameter | Value |
|---|---|
| Monitors | 123.27.128.154:6789, 123.27.128.155:6789, 123.27.128.156:6789 |
| Filesystem | cephfs_oe |
| Directory | /invenio/inveniotest |
| CephX user | client.fsinveniotest |
| CSI driver | rook-ceph.cephfs.csi.ceph.com |

## 3. Configure External Ceph Connection

**File: `external-ceph-connection.yaml`**

Create a CephConnection custom resource containing the external Ceph monitor addresses.

This registers the external Ceph cluster's monitor endpoints with the CSI Operator.

Namespace: `rook-ceph`

## 4. Configure ClientProfile

**File: `external-ceph-client-profile.yaml`**

Create a ClientProfile referencing the external Ceph connection.

The profile name is `external-ceph` and will be used as the `clusterID` in the PersistentVolume configuration.

The profile references the external connection and defines the CephFS client configuration.

Namespace: `rook-ceph`

## 5. Configure CephX Credentials

**File: `external-cephfs-secret.yaml`**

Create a Kubernetes Secret containing the external CephX credentials.

Required fields:

- `userID`: fsinveniotest
- `userKey`: External CephX client key

The key can be extracted from the existing Ceph keyring.

Store the key in Ansible Vault and never commit plaintext credentials to Git.

Namespace: `rook-ceph`

## 6. Create Static PersistentVolume

**File: `external-cephfs-pv.yaml`**

Create a static PersistentVolume referencing the existing external CephFS directory.

| Parameter | Value |
|---|---|
| Name | external-cephfs-pv |
| CSI driver | rook-ceph.cephfs.csi.ceph.com |
| Cluster ID | external-ceph |
| Filesystem | cephfs_oe |
| Root path | /invenio/inveniotest |
| Access mode | ReadWriteMany |
| Reclaim policy | Retain |
| Volume mode | Filesystem |

Important:

- `staticVolume` must be set to `true`.
- `volumeHandle` must be unique.
- The PV references the external CephX Secret.
- The capacity value is a Kubernetes declaration, not a CephFS quota.
- `Retain` protects external data when the PV is deleted.

## 7. Create PersistentVolumeClaim

**File: `external-cephfs-pvc.yaml`**

Create a PVC in the application namespace.

| Parameter | Value |
|---|---|
| Name | external-cephfs-pvc |
| Namespace | invenio |
| Access mode | ReadWriteMany |
| StorageClass | Empty (static PV) |
| Bound PV | external-cephfs-pv |

The PVC binds directly to the previously created static PV.

## 8. Mount Storage in Application Pods

Update the application Deployment to reference `external-cephfs-pvc`.

Mount path:

`/storage`

The application can now access the existing external CephFS directory through `/storage`.

## 9. Deployment Order

Apply the resources in the following order:

1. `external-ceph-connection.yaml`
2. `external-ceph-client-profile.yaml`
3. `external-cephfs-secret.yaml`
4. `external-cephfs-pv.yaml`
5. `external-cephfs-pvc.yaml`
6. Update and deploy the application Deployment.

## 10. Verification

Verify that the external Ceph configuration resources exist:

- CephConnection
- ClientProfile

Verify PV and PVC status.

Expected status:

- PV: Bound
- PVC: Bound

Finally, deploy a temporary test pod or use the application to verify that the filesystem is mounted and existing files are accessible.

## 11. Important Considerations

- Do not modify the existing Rook CephCluster configuration.
- Do not install another Ceph CSI driver.
- Do not modify the existing CSI Helm release.
- Keep external Ceph credentials in Ansible Vault.
- Ensure all Kubernetes worker nodes have connectivity to external Ceph MON and OSD addresses.
- Use `Retain` as the PV reclaim policy to protect external data.
- Avoid deleting or modifying existing files during initial testing.
- Ensure the CephX client has the required filesystem permissions.

**Result:** The existing Rook-managed CephFS CSI driver provides access to an external CephFS filesystem through a static PV/PVC, while the internal Rook Ceph cluster remains unchanged.

---

## Create a temporary test pod (TEST)

```yaml
# external-cephfs-test-pod.yaml
apiVersion: v1
kind: Pod
metadata:
  name: external-cephfs-test
  namespace: inveniordm
spec:
  restartPolicy: Never

  securityContext:
    runAsNonRoot: true
    runAsUser: 1000
    runAsGroup: 1000
    seccompProfile:
      type: RuntimeDefault

  containers:
    - name: cephfs-test
      image: busybox:1.36
      command:
        - sh
        - -c
        - |
          echo "External CephFS mounted successfully!"
          echo ""
          echo "Directory contents:"
          ls -lah /storage
          echo ""
          echo "Filesystem capacity:"
          df -h /storage
          echo ""
          echo "Keeping pod alive..."
          sleep 3600

      securityContext:
        allowPrivilegeEscalation: false
        readOnlyRootFilesystem: true
        capabilities:
          drop:
            - ALL

      volumeMounts:
        - name: external-storage
          mountPath: /storage
        - name: tmp
          mountPath: /tmp

  volumes:
    - name: external-storage
      persistentVolumeClaim:
        claimName: external-cephfs-pvc

    - name: tmp
      emptyDir: {}

# check logs
## kubectl logs external-cephfs-test -n invenio
```

---

# Resizing the PV and PVC

Suppose your external Ceph administrator increases the available quota from `1Ti` to `2Ti`.

You should:

1. Stop or scale down the application pods using the PVC.
2. Update the PV capacity from `1Ti` to `2Ti`.
3. Delete the existing PVC.
4. Recreate the PVC requesting `2Ti`.
5. Start the application pods again.

## 1. Update PV

**File:** `external-cephfs-pv.yaml`

Change:

    capacity:
      storage: 2Ti

## 2. Delete PVC

    kubectl delete pvc external-cephfs-pvc -n invenio

Your PV has `persistentVolumeReclaimPolicy: Retain`, so deleting the PVC will not delete the external CephFS data.

## 3. Recreate PVC

**File:** `external-cephfs-pvc.yaml`

Update:

    resources:
      requests:
        storage: 2Ti

Apply:

    kubectl apply -f external-cephfs-pvc.yaml

## 4. Verify

Check PV and PVC status:

    kubectl get pv external-cephfs-pv
    kubectl get pvc external-cephfs-pvc -n invenio

Both should show:

- Status: `Bound`
- Capacity: `2Ti`

## Important Considerations

- This is a PV/PVC rebinding procedure, not a CSI resize operation.
- Kubernetes does not resize the actual CephFS filesystem.
- The external Ceph administrator remains responsible for managing the actual storage quota.
- No changes are required to CephConnection, ClientProfile, CephX Secret or CSI driver.
- Verify the mounted filesystem capacity after restarting the application pods.
