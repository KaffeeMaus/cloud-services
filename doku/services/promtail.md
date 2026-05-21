# Dokumentation Promtail
Promtail ist ein Log-Collector, der Logdateien von Kubernetes-Pods und Systemen ausliest, mit Metadaten anreichert und an Loki zur zentralen Verarbeitung weiterleitet.
## ArgoCD & Kubernetes
Promtail wird durch ArgoCD in dem Namespace names "observability" deployed. Die Konfiguration für die ArgoCD-Applikation ist unter "kubernetes/argocd-apps" zu finden.

| Einstellung | Status (Ja/Nein) |
| :--- | :---: |
| **Automatischer Sync** | Ja |
| **Selbstheilung (SelfHeal)** | Ja |
| **Ressourcen löschen (Prune)** | Ja |
| **Namespace automatisch erstellen** | Ja |
| **Externe Value-Files nutzen** | Ja |

Von Grafana Labs wird ein Promtail-Helm-Chart zum Self-hosting angeboten. Dieses ist unter kubernetes/helm-charts abgelegt. Anpassungen dieses Charts werden nur über den sogenannten Helm-Values-Dateien realisiert.


## Helm Values
| Einstellung | Status (Ja/Nein) | Detail / Wert |
| :--- | :---: | :--- |
| **DaemonSet Deployment?** | **Ja** | Promtail läuft als DaemonSet auf jedem Node |
| **Positions-Datei konfiguriert?** | **Ja** | Speicherung unter `/run/promtail/positions.yaml` |
| **Loki-Client konfiguriert?** | **Ja** | Push an `http://loki:3100/loki/api/v1/push` |
| **Batching aktiviert?** | **Ja** | Batch-Größe 1 MB, Batch-Wartezeit 1 s |
| **Retry / Backoff konfiguriert?** | **Ja** | Exponentieller Backoff bis 5 Min, max. 10 Retries |
| **Kubernetes Log-Scraping aktiv?** | **Ja** | Logs aus `/var/log/pods` und Docker-Containern |
| **CRI-Parsing aktiviert?** | **Ja** | Nutzung der `cri` Pipeline-Stage |
| **Kubernetes Labels extrahiert?** | **Ja** | Namespace, Pod, Container, Node, App, Component |
| **ServiceMonitor aktiviert?** | **Nein** | Kein Prometheus-Scraping für Promtail |
| **Security Hardening aktiv?** | **Ja** | Keine Privilegien, alle Capabilities gedroppt |

Promtail läuft als DaemonSet auf jedem Kubernetes-Node, um Logs von allen Pods im Cluster zu sammeln. Durch Tolerations für Control-Plane-Nodes wird eine vollständige Cluster-Observability gewährleistet. Die Log-Quellen werden über Host-Mounts bereitgestellt: /var/log/pods/ für Kubernetes-Logs und /var/lib/docker/containers/ für Docker-Logs (beide read-only), sowie /run/promtail/ für die Positions-Datei (read-write). Die Positions-Datei speichert den Fortschritt der Log-Verarbeitung, um Duplikate nach Pod-Neustarts zu verhindern.

Promtail läuft mit minimalen Berechtigungen: kein privilegierter Modus, alle Linux-Capabilities entfernt, keine Privilege-Eskalation möglich.Schreibzugriff auf das Root-Dateisystem ist ausschließlich für die Positions-Datei notwendig.

Die Log-Pipeline funktioniert wie folgt: Ein CRI-Parser verarbeitet das Container-Log-Format und extrahiert Timestamps und Log-Level. Anschließend werden automatisch Kubernetes-Metadaten als Labels hinzugefügt - darunter Namespace, Pod-Name, Container-Name, Node-Name und App-Labels. Diese Metadaten ermöglichen späteres Filtern und Suchen in Grafana. Die Logs werden in 1-Sekunden-Batches oder bei 1 MB Größe an Loki gesendet. Bei Fehlern greift eine Exponential-Backoff-Retry-Logik mit bis zu 10 Wiederholungen.

Der Workflow ist vollautomatisch: Promtail erkennt neue Pods via Kubernetes-API, liest kontinuierlich deren Logs, reichert sie mit Metadaten an, batcht sie und sendet sie an Loki. Die Position wird persistiert, sodass nach einem Neustart keine Logs verloren gehen oder doppelt gesendet werden.