# [ArgoCD Image Updater](https://github.com/argoproj-labs/argocd-image-updater)
.
.

### todo
* create pull secret for registry in gitlab (invenio)
* update the values.yaml with vars to take url and so on.


### Add argocd-image-updater annotations

**Manifest:**

```bash
kind: Application
metadata:
  name: app-name
  namespace: argocd
  annotations:
    argocd-image-updater.argoproj.io/image-list: "<your_app_name>=<registry>"
    argocd-image-updater.argoproj.io/<your_app_name>.update-strategy: digest
```

**ArgoCD UI:**
<div style="text-align: center;">
<img src="./templates/assets/argocd-ui.png" alt="argocd-ui" width="800"/>
</div>


