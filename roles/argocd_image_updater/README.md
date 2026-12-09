# Argo CD Image Updater

[Argo CD Image Updater](https://github.com/argoproj-labs/argocd-image-updater) automatically detects new container image digests and updates the corresponding Argo CD applications.

This setup uses the **digest update strategy** to track changes to an existing image tag without requiring new tags for every image build.

## 1. Prerequisites

Before configuring Image Updater, make sure you have:

- Argo CD installed and running.
- Argo CD Image Updater installed in the cluster.
- Access to the GitLab Container Registry.
- A GitLab access token with the `read_registry` permission.

The GitLab credentials must be configured so that Image Updater can access private container images.

## 2. Configure the Container Image

Define the image in your Helm `values.yaml` file.

```yaml
# values.yaml
image:
  registry: registry.gitlab.tugraz.at
  repository: invenio/repository
  tag: "test"
  pullPolicy: Always
```

The `test` tag is used as the tracking reference. Image Updater checks whether the digest associated with this tag has changed.

## 3. Create an ImageUpdater Custom Resource

Create an `ImageUpdater` custom resource to configure image tracking for the `inveniordm` application.

See the official documentation: [Creating an ImageUpdater Custom Resource](https://argocd-image-updater.readthedocs.io/en/stable/configuration/applications/#creating-an-imageupdater-custom-resource).

Create `imageupdater.yaml`:

```yaml
apiVersion: argocd-image-updater.argoproj.io/v1alpha1
kind: ImageUpdater
metadata:
  name: inveniordm
  namespace: argocd
spec:
  commonUpdateSettings:
    updateStrategy: digest

  writeBackConfig:
    method: argocd

  applicationRefs:
    - namePattern: inveniordm
      images:
        - alias: invenio
          imageName: registry.gitlab.tugraz.at/invenio/repository:test
```

Apply the resource:

```bash
kubectl apply -f imageupdater.yaml
```

### Configuration explanation

| Parameter | Description |
|---|---|
| `updateStrategy: digest` | Tracks changes to the digest of the specified image tag. |
| `writeBackConfig.method: argocd` | Writes image updates directly to the Argo CD Application specification. |
| `namePattern` | Specifies the Argo CD application to update. |
| `alias` | Identifies the image within the ImageUpdater configuration. |
| `imageName` | Specifies the container image and tag to monitor. |

## 4. Verify ImageUpdater

Check whether the ImageUpdater resource has been created:

```bash
kubectl get imageupdater -n argocd
```

Check the Image Updater controller logs:

```bash
kubectl logs -n argocd deployment/argocd-image-updater-controller --since=5m
```

Look for messages indicating that the image was successfully checked and updated.

## 5. Verify the Argo CD Application

After Image Updater detects a new digest, it updates the corresponding Argo CD Application specification.

For example, the following parameters are added to the Helm source:

```yaml
sources:
  - repoURL: https://inveniosoftware.github.io/helm-invenio
    targetRevision: 0.16.0
    helm:
      valueFiles:
        - $values/argocd/qa/values.yaml
      parameters:
        - name: image.name
          value: registry.gitlab.tugraz.at/invenio/repository
          forceString: true
        - name: image.tag
          value: test@sha256:85fc2da663622ba2ec3b158355c1dcc89e2be1e40afd2d7a12dcba125b2a4bb3
          forceString: true
```

**Important:** The digest shown above is an example. The actual digest is determined by Image Updater.

You can inspect the application configuration using:

```bash
kubectl get application inveniordm -n argocd -o yaml
```

## 6. Verify the Deployment

After Argo CD reconciles the application, verify that the updated image is deployed.

Check the Deployment:

```bash
kubectl get deployment inveniordm-web -n inveniordm -o yaml
```

Check the running pod image:

```bash
kubectl get pods -n inveniordm \
  -o jsonpath='{range .items[*]}{.metadata.name}{"\t"}{range .status.containerStatuses[*]}{.imageID}{"\n"}{end}{end}'
```

The image digest reported by the running container should match the digest configured in the Argo CD Application.

---

## References

- [Argo CD Image Updater – GitHub](https://github.com/argoproj-labs/argocd-image-updater)
- [Image Updater – Official Documentation](https://argocd-image-updater.readthedocs.io/en/stable/)
- [Creating an ImageUpdater Custom Resource](https://argocd-image-updater.readthedocs.io/en/stable/configuration/applications/#creating-an-imageupdater-custom-resource)

**One important detail:** With `writeBackConfig.method: argocd`, Image Updater modifies the Argo CD Application specification directly. It does not commit the updated digest to your external GitLab Helm values repository. This is intentional in the configuration above.
