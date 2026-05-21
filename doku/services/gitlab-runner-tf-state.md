# Terraform GitLab Pipeline Setup

## Übersicht

Diese Dokumentation beschreibt die Einrichtung einer GitLab CI/CD Pipeline für Terraform und das Migrieren des Terrafrom States in GitLab

**Hinweise:**
- Die Pipeline ist nicht zwingend erforderlich. Der Terraform State kann in GitLab als Terraform State abgelegt werden, während Terraform-Befehle weiterhin lokal ausgeführt werden
- Mit der Pipeline werden keine Terraform-Befehle mehr lokal ausgeführt. Stattdessen wird der Code-Stand nach GitLab gepusht, wodurch die Pipeline automatisch aktiviert wird und die Infrastruktur anpasst
- Für die Pipeline wird ein GitLab Runner benötigt, der auf einem separaten Server laufen muss
- Der Runner muss nicht von außen erreichbar sein, er pollt kontinuierlich beim GitLab-Server nach neuen Aufgaben
- Die Runner-Konfiguration liegt unter: `/etc/gitlab-runner/config.toml`

## GitLab Runner Installation

### 1. Vorbereitungen und Docker installieren

```bash
sudo apt update 
sudo apt install -y docker.io 
sudo systemctl enable docker 
sudo systemctl start docker 
sudo usermod -aG docker gitlab-runner 
```

### 2. Terraform auf VM installieren

```bash
wget https://releases.hashicorp.com/terraform/1.14.3/terraform_1.14.3_linux_amd64.zip
unzip terraform_1.14.3_linux_amd64.zip
sudo mv terraform /usr/local/bin/ 
```

### 3. GitLab Runner auf VM installieren

```bash
curl -L https://packages.gitlab.com/install/repositories/runner/gitlab-runner/script.deb.sh | sudo bash 
sudo apt install gitlab-runner 
```

### 4. GitLab Projekt Runner erstellen

1. Navigiere zu: **Project → Settings → CI/CD → Runners**
2. Klicke auf: **Create project runner**

![GitLab-Runner-Config-UI](./images/runner-config-ui.png)

### 5. Runner registrieren

```bash
sudo gitlab-runner register
```

**Hinweise:**
- Hier wird der Runner Token benötigt
- Bei Bedarf Runner neustarten: `sudo gitlab-runner restart`
- Anschließend sollte der Runner in GitLab als `online` angezeigt werden

![GitLab-Runner-Config-CLI](./images/runner-config-cli.png)

## Terraform State in GitLab einrichten (mit Pipeline)

### 1. Umgebung herunterfahren

Fahre die bestehende Terraform-Umgebung herunter, damit der State leer ist.

### 2. Personal Access Token erstellen

1. Navigiere zu: **Profil → Edit Profil → Personal access tokens**
2. Klicke auf: **Add new token**

### 3. Variablen in GitLab anlegen

Navigiere zu: **Project → Settings → CI/CD → Variables → Add variable**

Erstelle folgende Variablen (beide vom Typ **File**):

#### SSH_PUBLIC_KEY
Der Public Key, welcher im Terraform-File hinterlegt ist (z.B. `~/.ssh/id_cloudservices.pub`)

#### TFVARS_PRODUCTION
Inhalt der Datei `terraform.tfvars`:

```hcl
auth_url    = "https://private-cloud.informatik.hs-fulda.de:5000/v3"
tenant      = "CloudServ9"
region      = "RegionOne"
username    = "CloudServ9"
password    = "<Passwort>"
router      = "CloudServ9-router"
dns_servers = ["10.33.16.100", "8.8.8.8"]
pubnet_name = "ext_net"
cacert_file = "./os-trusted-cas"
```

### 4. Lokalen State migrieren

1. Navigiere zu: **Project → Operate → Terraform states**
2. Kopiere den Terraform init Command
3. Hänge ggf. `-migrate-state` an den `terraform init` Befehl an

**Beispiel:**

```bash
export GITLAB_ACCESS_TOKEN=<YOUR-ACCESS-TOKEN>
export TF_STATE_NAME=main
terraform init \
    -backend-config="address=https://git-ce.rwth-aachen.de/api/v4/projects/30555/terraform/state/$TF_STATE_NAME" \
    -backend-config="lock_address=https://git-ce.rwth-aachen.de/api/v4/projects/30555/terraform/state/$TF_STATE_NAME/lock" \
    -backend-config="unlock_address=https://git-ce.rwth-aachen.de/api/v4/projects/30555/terraform/state/$TF_STATE_NAME/lock" \
    -backend-config="username=nico.kress" \
    -backend-config="password=$GITLAB_ACCESS_TOKEN" \
    -backend-config="lock_method=POST" \
    -backend-config="unlock_method=DELETE" \
    -backend-config="retry_wait_min=5"
```

### 5. HTTP Backend in main.tf konfigurieren

Füge folgende Konfiguration in deine `main.tf` ein:

```hcl
terraform {
  backend "http" {
  }
}
```

### 6. Pipeline-Datei erstellen

Erstelle eine Datei `.gitlab-ci.yml` im Projekt-Root mit folgendem Inhalt:

```yaml
stages:
  - check
  - plan
  - apply

variables:
  TF_VERSION: "1.14.3"
  GIT_SUBMODULE_STRATEGY: recursive
  TF_PLUGIN_CACHE_DIR: "$CI_PROJECT_DIR/terraform-plugin-cache"

cache:
  key: terraform-plugins-global
  paths:
    - terraform-plugin-cache/

default:
  image:
    name: hashicorp/terraform:${TF_VERSION}
    entrypoint: [""]
  tags:
    - docker

.terraform:
  script:
    - |
      mkdir -p $TF_PLUGIN_CACHE_DIR
      terraform init \
        -backend-config=address=${CI_API_V4_URL}/projects/${CI_PROJECT_ID}/terraform/state/main \
        -backend-config=lock_address=${CI_API_V4_URL}/projects/${CI_PROJECT_ID}/terraform/state/main/lock \
        -backend-config=unlock_address=${CI_API_V4_URL}/projects/${CI_PROJECT_ID}/terraform/state/main/lock \
        -backend-config=username=gitlab-ci-token \
        -backend-config=password=${CI_JOB_TOKEN} \
        -backend-config=lock_method=POST \
        -backend-config=unlock_method=DELETE \
        -backend-config=retry_wait_min=5
    - export TF_VAR_ssh_public_key_path=$SSH_PUBLIC_KEY
    - cp $TFVARS_PRODUCTION terraform.tfvars
    - export TF_VAR_ssh_public_key_path=$SSH_PUBLIC_KEY
    
validate:
  stage: check
  extends: .terraform
  script:
    - !reference [.terraform, script]
    - terraform validate
  tags:
    - docker

plan:
  stage: plan
  extends: .terraform
  script:
    - !reference [.terraform, script]
    - terraform plan
  rules:
    - if: $CI_COMMIT_BRANCH == $CI_DEFAULT_BRANCH
  tags:
    - docker

apply:
  stage: apply
  extends: .terraform
  script:
    - !reference [.terraform, script]
    - terraform apply -auto-approve
  rules:
    - if: $CI_COMMIT_BRANCH == $CI_DEFAULT_BRANCH
  tags:
    - docker
```

### 7. In GitLab pushen

Committe alle Änderungen und pushe sie nach GitLab. Die Pipeline wird automatisch gestartet.

## Pipeline-Stages

Die Pipeline besteht aus drei Stages:

1. **check** - Validiert die Terraform-Konfiguration
2. **plan** - Erstellt einen Terraform-Plan (nur auf dem Default-Branch)
3. **apply** - Wendet die Änderungen an (nur auf dem Default-Branch)

## Probleme
Häufig kommt ein Fehler in der ersten Stage mit der Fehlermelung:
```
fatal: unable to access 'https://git-ce.rwth-aachen.de/nico.kress/cloud-services.git/': Recv failure: Connection reset by peer
``` 
Dieser Fehler ist auf Netzwerkprobleme zurückzuführen und nach einem erneuten Start des Jobs läuft die Pipeline meistens sauber durch.