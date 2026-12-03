# [ArgoCD Image Updater](https://github.com/argoproj-labs/argocd-image-updater)
.



## Usage:
make sure you have a access token in gitlab created with read_registry permissions


**add tag you want to get digest updates**
```yaml
# values.yaml
image:
  registry: registry.gitlab.tugraz.at
  repository: invenio/repository
  tag: "test"
  pullPolicy: Always
```

**[Create imageUpdater custom resource](https://argocd-image-updater.readthedocs.io/en/stable/configuration/applications/#creating-an-imageupdater-custom-resource)**

TODO: Git write-back


```yaml
# kubectl apply -f imageupdater.yaml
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
            
# check
## kubectl get imageupdater -n argocd

# logs
## kubectl logs -n argocd deployment/argocd-image-updater-controller --since=5m
```
