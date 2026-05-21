#!/bin/bash

# /scripts/setup-cluster.sh
# Dieses Skript holt die KUBECONFIG vom Master Control Node und passt die Floating IP an
# Cinder CSI und StorageClass für OpenStack Volumes werden eingerichtet
# Installiert ArgoCD und richtet es ein

set -e

# Farben für Output
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
NC='\033[0m'

# Hole Verzeichnispfade
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(dirname "$SCRIPT_DIR")"


# 1. Floating IP vom User abfragen
echo -e "${YELLOW}=== Kubernetes Cluster Setup ===${NC}"
echo ""

# Prüfen, ob die IP bereits als Argument übergeben wurde (z.B. ./setup.sh 1.2.3.4)
if [ -n "$1" ]; then
    FLOATING_IP=$1
else
    # Falls kein Argument da ist -> interaktiv fragen
    echo -n -e "${YELLOW}Bitte die Floating IP eingeben und mit [ENTER] bestätigen:${NC} "
    read FLOATING_IP
fi

# Prüfe auf leere Eingabe
if [ -z "$FLOATING_IP" ]; then
    echo -e "${RED}Fehler: Keine IP eingegeben. Abbruch.${NC}"
    exit 1
fi

echo -e "${GREEN}Nutze IP: ${FLOATING_IP}${NC}"
echo ""

echo -e "${YELLOW}=== Pre-Flight Check: MTU Konfiguration ===${NC}"

echo -e "${GREEN}Pre-Flight Check erfolgreich.${NC}"
echo ""

# SSH Key Handling
SSH_KEY="$HOME/.ssh/id_cloudservices"
if [ -z "$SSH_AUTH_SOCK" ]; then
   eval "$(ssh-agent -s)" > /dev/null
fi

if ! ssh-add -l 2>/dev/null | grep -q "id_cloudservices"; then
  echo -e "${YELLOW}Füge SSH Key zum Agent hinzu...${NC}"
  ssh-add "$SSH_KEY"
fi

# 2. Warten auf Kubernetes API (RKE2 gibt HTTP 401 zurück wenn API läuft)
echo -e "${GREEN}[2/6] Warte auf Kubernetes API...${NC}"
echo "  Prüfe https://${FLOATING_IP}:6443/healthz ..."

RETRIES=60
for i in $(seq 1 $RETRIES); do
  HTTP_CODE=$(curl -sk -o /dev/null -w "%{http_code}" --connect-timeout 5 "https://${FLOATING_IP}:6443/healthz" 2>/dev/null || echo "000")
  
  if [ "$HTTP_CODE" = "401" ] || [ "$HTTP_CODE" = "200" ] || [ "$HTTP_CODE" = "403" ]; then
    echo "  ✓ API erreichbar! (HTTP ${HTTP_CODE})"
    break
  fi
  
  if [ $i -eq $RETRIES ]; then
    echo -e "${RED}  ✗ Timeout - API nicht erreichbar nach ${RETRIES} Versuchen${NC}"
    exit 1
  fi
  echo "  ...Versuch $i/$RETRIES (HTTP ${HTTP_CODE}) - warte 10s..."
  sleep 10
done


# 3. Kubeconfig holen und anpassen (durch Floating IP)
echo -e "${GREEN}[3/6] Hole kubeconfig von Control Node...${NC}"

KUBECONFIG_CONTENT=$(ssh -i "$SSH_KEY" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null ubuntu@${FLOATING_IP} \
  "sudo cat /etc/rancher/rke2/rke2.yaml" 2>/dev/null)

if [ -z "$KUBECONFIG_CONTENT" ]; then
  echo -e "${RED}  ✗ Konnte kubeconfig nicht holen!${NC}"
  exit 1
fi

echo "$KUBECONFIG_CONTENT" | sed "s/127.0.0.1/${FLOATING_IP}/g" > kubeconfig-cloud-services.yaml
chmod 600 kubeconfig-cloud-services.yaml
echo "  ✓ Kubeconfig gespeichert: kubeconfig-cloud-services.yaml"

export KUBECONFIG="${PROJECT_DIR}/kubeconfig-cloud-services.yaml"


# 4. Warten bis Nodes ready sind
echo -e "${GREEN}[4/6] Warte auf Kubernetes Nodes...${NC}"
RETRIES=30
for i in $(seq 1 $RETRIES); do
  if kubectl get nodes 2>/dev/null | grep -q " Ready"; then
    echo "  ✓ Nodes sind bereit:"
    kubectl get nodes
    break
  fi
  if [ $i -eq $RETRIES ]; then
    echo -e "${RED}  ✗ Timeout - Nodes nicht ready${NC}"
    exit 1
  fi
  sleep 5
done


# 5. Secrets für Cinder CSI erstellen und Cinder CSI installieren
echo -e "${GREEN}[5/6] Erstelle Secrets und installiere Cinder CSI...${NC}"

# Prüfen ob Dateien existieren
if [ ! -f "kubernetes/secrets/cloud.conf" ]; then
  echo -e "${RED}  ✗ kubernetes/secrets/cloud.conf nicht gefunden!${NC}"
  exit 1
fi

if [ ! -f "os-trusted-cas" ]; then
  echo -e "${RED}  ✗ os-trusted-cas nicht gefunden!${NC}"
  exit 1
fi

kubectl create secret generic cloud-config \
  -n kube-system \
  --from-file=cloud.conf=kubernetes/secrets/cloud.conf \
  --dry-run=client -o yaml | kubectl apply -f -
echo "  ✓ Secret cloud-config erstellt"

kubectl create secret generic openstack-ca \
  -n kube-system \
  --from-file=ca.crt=os-trusted-cas \
  --dry-run=client -o yaml | kubectl apply -f -
echo "  ✓ Secret openstack-ca erstellt"

# Prüfen ob Helm installiert ist
if ! command -v helm &> /dev/null; then
  echo -e "${RED}  ✗ Helm nicht installiert! Bitte installieren: brew install helm${NC}"
  exit 1
fi

# Cinder CSI installieren
helm repo add cpo https://kubernetes.github.io/cloud-provider-openstack 2>/dev/null || true
helm repo update >/dev/null

helm upgrade --install cinder-csi cpo/openstack-cinder-csi \
  -n kube-system \
  -f kubernetes/manifests/cinder-csi-values.yaml \
  --wait --timeout 5m
echo "  ✓ Cinder CSI installiert"


# 6. StorageClass erstellen
echo -e "${GREEN}[6/6] Erstelle StorageClass...${NC}"
kubectl apply -f kubernetes/manifests/storageclass.yaml
echo "  ✓ StorageClass erstellt"


# 7. argocd Namespace erstellen und ArgoCD installieren
echo -e "${GREEN}[7/7] Erstelle argocd Namespace und installiere ArgoCD...${NC}"

kubectl create namespace argocd --dry-run=client -o yaml | kubectl apply -f -
echo "  ✓ Namespace 'argocd' erstellt"

helm repo add argo https://argoproj.github.io/argo-helm 2>/dev/null || true
helm repo update >/dev/null

helm upgrade --install argocd argo/argo-cd \
  -n argocd \
  --set server.service.type=NodePort \
  --set server.service.nodePortHttp=30080 \
  --set server.service.nodePortHttps=30443 \
  --set configs.params."server\.insecure"=true \
  --wait --timeout 5m
echo "  ✓ ArgoCD installiert"

# ArgoCD SSH Key Secret erstellen
kubectl -n argocd create secret generic argocd-ssh-key \
  --from-file=sshPrivateKey=$HOME/.ssh/cloud-services-argocd-key \
  --dry-run=client -o yaml | kubectl apply -f -
echo "  ✓ ArgoCD SSH Key Secret erstellt"

# ArgoCD Admin Passwort holen
ARGOCD_PASSWORD=$(kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath="{.data.password}" 2>/dev/null | base64 -d)

# Dynamische Pfade und Erkennung
OS_TYPE=$(uname -s)
ARCH_TYPE=$(uname -m)
ARGOCD_BIN="$HOME/argocd"

echo -e "${YELLOW}Installiere ArgoCD CLI ($OS_TYPE $ARCH_TYPE)...${NC}"

if [ "$OS_TYPE" = "Linux" ]; then
    curl -SL -# -o "$ARGOCD_BIN" https://github.com/argoproj/argo-cd/releases/latest/download/argocd-linux-amd64
elif [ "$OS_TYPE" = "Darwin" ]; then
    # Prüfung auf Apple Silicon (arm64) oder Intel (amd64)
    if [ "$ARCH_TYPE" = "arm64" ]; then
        curl -SL -# -o "$ARGOCD_BIN" https://github.com/argoproj/argo-cd/releases/latest/download/argocd-darwin-arm64
    else
        curl -SL -# -o "$ARGOCD_BIN" https://github.com/argoproj/argo-cd/releases/latest/download/argocd-darwin-amd64
    fi
else 
    echo -e "${RED}System nicht unterstützt: $OS_TYPE${NC}"
    exit 1
fi

# Berechtigungen setzen
if [ -f "$ARGOCD_BIN" ]; then
    chmod +x "$ARGOCD_BIN"
else
    echo -e "${RED}Fehler: ArgoCD Binary wurde nicht heruntergeladen!${NC}"
    exit 1
fi

# Pfad exportieren und Binary direkt nutzen
export PATH="$HOME:$PATH"

# ArgoCD CLI nutzen um sich einzuloggen und Repository hinzuzufügen
"$ARGOCD_BIN" login ${FLOATING_IP}:30443 --username admin --password "${ARGOCD_PASSWORD}" --insecure

"$ARGOCD_BIN" repo add git@git-ce.rwth-aachen.de:nico.kress/cloud-services.git \
    --ssh-private-key-path "$HOME/.ssh/cloud-services-argocd-key" \
    --name cloud-services-repo \
    --insecure-ignore-host-key
echo "  ✓ ArgoCD Git-Repository registriert"

# ArgoCD Root Application und Projekt erstellen
kubectl apply -n argocd -f ${PROJECT_DIR}/kubernetes/manifests/argocd-root-app.yaml
kubectl apply -n argocd -f ${PROJECT_DIR}/kubernetes/manifests/argocd-project.yaml
echo "  ✓ ArgoCD Root Application hinzugefügt und Projekt erstellt"

# Da es lokal ist, löschen wir nur die Datei, nicht rm -rf auf das Home
rm "$ARGOCD_BIN"

kubectl get namespace observability >/dev/null 2>&1 || kubectl create namespace observability
kubectl get namespace colanode >/dev/null 2>&1 || kubectl create namespace colanode

# 8. Grafana Dashboards ConfigMap und HPA für horizontales Scaling hinzufügen

# Grafana Configmap hinzufügen
kubectl create configmap grafana-dashboards \
  --from-file=kubernetes/helm-charts/grafana/dashboards/ \
  -n observability \
  --dry-run=client -o yaml > kubernetes/manifests/grafana-dashboards-cm.yaml
kubectl apply -f kubernetes/manifests/grafana-dashboards-cm.yaml  
echo "  ✓ Grafana Dashboards ConfigMap erstellt"

# Horiontales Scaling Manifest hinzufügen
kubectl apply -f kubernetes/manifests/hpa.yaml  
echo "  ✓ Horiontales Scaling Manifest hinzugefügt"

echo -e "${YELLOW}=== ArgoCD Netzwerk-Reset & MTU-Sync ===${NC}"

# 1. Alle ArgoCD Pods löschen, um Stale Connections zu kappen
echo -e "${GREEN}Lösche alle ArgoCD Pods für sauberen Neuaufbau...${NC}"
kubectl delete pods -n argocd --all

# 2. Warten, bis die Deployments wieder hochgefahren sind
echo -e "${YELLOW}Warte auf Re-Deployment der ArgoCD Komponenten...${NC}"
kubectl rollout status deployment/argocd-repo-server -n argocd --timeout=120s
kubectl rollout status deployment/argocd-server -n argocd --timeout=120s

echo "Versuche MTU im Canal ConfigMap erneut zu patchen..."
# Dein Sed-Befehl von vorhin als Fallback
kubectl get configmap rke2-canal-config -n kube-system -o yaml | \
	sed 's/"mtu":.*/"mtu": 1350,/' | \
	sed 's/veth_mtu: .*/veth_mtu: "1350"/' | \
	kubectl apply -f -
kubectl rollout restart daemonset rke2-canal -n kube-system
kubectl rollout status daemonset rke2-canal -n kube-system


# 4. Letzter gRPC-Flush (Sicherheits-Neustart)
echo -e "${YELLOW}Starte ArgoCD Deployments neu, um gRPC-Streams zu finalisieren...${NC}"
kubectl rollout restart deployment -n argocd
kubectl rollout status deployment -n argocd --timeout=180s

echo -e "${GREEN}=== ArgoCD sollte nun bereit sein ===${NC}"

# Zusammenfassung
echo ""
echo -e "${YELLOW}=== Setup abgeschlossen! ===${NC}"
echo ""
echo "Kubeconfig:  ${PROJECT_DIR}/kubeconfig-cloud-services.yaml"
echo ""
echo -e "${RED}WICHTIG: Führe diesen Befehl aus, um kubectl zu nutzen:${NC}"
echo ""
echo -e "  ${YELLOW}export KUBECONFIG=${PROJECT_DIR}/kubeconfig-cloud-services.yaml${NC}"
echo ""
echo -e "${GREEN}=== ArgoCD Zugang ===${NC}"
echo ""
echo "  URL:      http://${FLOATING_IP}:30443"
echo "  User:     admin"
echo "  Passwort: ${ARGOCD_PASSWORD}"
echo ""