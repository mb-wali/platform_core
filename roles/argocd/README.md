# ArgoCD

---
# Add gitlab repo for argocd
.

# 1\. Create a GitLab Project Access Token

In GitLab:

1. Open your repository: `https://gitlab.tugraz.at/rdm/argocd-deployments`.
2. Navigate to **Settings → Access tokens**.
3. Click **Add new token**.

Use these settings:

| Setting | Value |
| --- | --- |
| Token name | `argocd-deployments` |
| Description | Argo CD AVP external Helm values access |
| Expiration date | Choose an appropriate rotation period |
| Role | Developer |
| Scope | `read_repository` |

Click **Create project access token**.

The `read_repository` scope is sufficient for Git-over-HTTPS cloning.

**Important:** Save the token immediately. GitLab displays it only once.

# 2\. Configure Ansible Variables

Add these variables to your Ansible Vault-encrypted variables:

yaml

```yaml
argocd_repositories:
  - name: gitlab-argocd-deployments
    url: https://gitlab.tugraz.at/rdm/argocd-deployments.git
    username: "project_xxxxx_bot"
    password: "glpat-xxxxxxxxxxxxxxxx"
    type: git

```


**Important:** Use the username GitLab generates for the project access token, not your personal GitLab username.

For a Project Access Token, GitLab automatically creates a bot user associated with the project.

You can find its username here:

1. Open your GitLab project: `https://gitlab.tugraz.at/rdm/argocd-deployments`.
2. Go to **Manage → Members** (in some GitLab versions, **Project information → Members**).
3. Look for a bot account named something like `project_123_bot`.
4. Its username is what you need for `GITLAB_USERNAME`.

---

# Issues

```bash
grpc.error="server.secretkey is missing"
grpc.service=cluster.SettingsService
```

**Fix the missing key**

```bash
kubectl patch secret argocd-secret -n argocd \
  --type merge \
  -p "{\"stringData\":{\"server.secretkey\":\"$(openssl rand -hex 32)\"}}"
```