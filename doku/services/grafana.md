# Dokumentation Grafana
Grafana ist eine Open-Source-Plattform zur Visualisierung und Analyse von Metriken und Logs und ermöglicht durch Dashboards einen zentralen Überblick über den Zustand und die Performance des Systems.
## ArgoCD & Kubernetes
Grafana wird durch ArgoCD in dem Namespace names "observability" deployed. Die Konfiguration für die ArgoCD-Applikation ist unter "kubernetes/argocd-apps" zu finden.

| Einstellung | Status (Ja/Nein) |
| :--- | :---: |
| **Automatischer Sync** | Ja |
| **Selbstheilung (SelfHeal)** | Ja |
| **Ressourcen löschen (Prune)** | Ja |
| **Namespace automatisch erstellen** | Ja |
| **Externe Value-Files nutzen** | Ja |

Von Grafana Labs wird ein Grafana-Helm-Chart zum Self-hosting angeboten. Dieses ist unter kubernetes/helm-charts abgelegt. Anpassungen dieses Charts werden nur über den sogenannten Helm-Values-Dateien realisiert.


## Helm Values
| Einstellung | Status (Ja/Nein) | Detail / Wert |
| :--- | :---: | :--- |
| **Persistenz?** | **Ja** | Nutzung der Open-Stack Cinder-Default Volumes |
| **Serviceerreichbarkeit?** | **Ja** | Der Grafana-Service ist als Node-Port konfiguriert und über den Port 32323 über die Floating-IP erreichbar.|
| **Datenquellen hinterlegt?** | **Ja** | Die Datenquellen aus dem Cluster Prometheus und Loki werden automatisch in Grafana hinterlegt.|
| **Vorkonfigurierte Dashboards** | **Ja** | Vorkonfigurierte Dashboards werden über eine Configmap geladen und sind direkt bei Initialisierung vorhanden.|

Grafana wurde als zentrales Dashboard für Logs und Metriken deployt. Zwei Datasources sind vorkonfiguriert: Prometheus als Standard-Datasource für Metriken und Loki für Logs. Beide nutzen Proxy-Zugriff über den Grafana-Server. Vorkonfigurierte Dashboards können im Grafana-Helm-Chart unter `/dashboards` als json-Datei hinterlegt werden. Mit folgendem Befehl wird im Setup-Skript das Manifest für die ConfigMap auf Basis der hinterlegten Dashboards erstellt:

        kubectl create configmap grafana-dashboards \
        --from-file=kubernetes/helm-charts/grafana/dashboards/ \
        -n observability \
        --dry-run=client -o yaml > kubernetes/manifests/grafana-dashboards-cm.yaml

Anschließend wird im Setup-Skript das Manifest angewendet:

    kubectl apply -f kubernetes/manifests/grafana-dashboards-cm.yaml  

Nun sind die vorkonfigurierten Dashboards über die ConfigMap für Grafana in ArgoCD nutzbar.
Aktuell sind vorkonfigurierte Dashboards für Loki, Prometheus und den HPA-Load-Test hinterlegt.

 Der Grafana-Service ist als NodePort auf Port 32323 konfiguriert, wodurch direkter Zugriff über `http://<node-ip>:32323` ohne Ingress möglich ist. 
 Ein 5 GiB Cinder-Volume speichert die Grafana-Daten persistent.

## Problematiken
### Volume-Blockade bei Rolling-Updates
 Da Cinder-default im ReadWriteOnce-Modus (RWO) läuft, kann das Volume nur von einem Pod gleichzeitig gemountet werden. Bei Rolling Updates blockiert der neue Pod, da der alte Pod das Volume noch hält. 
 Deshalb wurde Deployment-Strategie auf "Recreate" gesetzt. "Recreate" stoppt zunächst den alten Pod vollständig, gibt das Volume frei und startet dann den neuen Pod. Die Konsequenz ist eine kurze Downtime von 30-60 Sekunden bei Updates, aber Daten bleiben erhalten.

### Dashboard-Bereitstellung in ArgoCd
Ein zentrales Problem war die Dashboard-Bereitstellung via ArgoCD. ArgoCD kann nicht direkt auf das Git-Repository-Dateisystem im Cluster zugreifen. Wodurch die pre-configured Dashboards nicht aus dem Grafana-Helm-Chart refernziert werden können

 Die Lösung: Dashboard-JSON-Definitionen werden in eine ConfigMap eingebettet, die ArgoCD ins Cluster synchronisiert. Grafana mountet diese ConfigMap automatisch, und der Dashboard-Provider lädt die Dashboards beim Start. Dies ist GitOps-konform und ermöglicht Versionskontrolle für Dashboards.


## Verbesserungen
Verbesserungspotenzial besteht durch Migration auf Shared Storage, was ReadWriteMany-Zugriff ermöglichen würde. Dies würde Rolling Updates ohne Downtime, horizontale Skalierung mit mehreren Replicas und bessere Verfügbarkeit ermöglichen. 