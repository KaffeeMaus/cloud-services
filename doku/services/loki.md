# Dokumentation Loki
Loki ist ein skalierbares Log-Aggregationssystem von Grafana Labs, das Logdaten effizient sammelt, speichert und durch Labels durchsuchbar macht, ohne dabei hohe Kosten für Indexierung zu verursachen.
## ArgoCD & Kubernetes
Loki wird durch ArgoCD in dem Namespace names "observability" deployed. Die Konfiguration für die ArgoCD-Applikation ist unter "kubernetes/argocd-apps" zu finden.

| Einstellung | Status (Ja/Nein) |
| :--- | :---: |
| **Automatischer Sync** | Ja |
| **Selbstheilung (SelfHeal)** | Ja |
| **Ressourcen löschen (Prune)** | Ja |
| **Namespace automatisch erstellen** | Ja |
| **Externe Value-Files nutzen** | Ja |

Von Grafana Labs wird ein Loki-Helm-Chart zum Self-hosting angeboten. Dieses ist unter kubernetes/helm-charts abgelegt. Anpassungen dieses Charts werden nur über den sogenannten Helm-Values-Dateien realisiert.

## Helm Values
| Einstellung | Status (Ja/Nein) | Detail / Wert |
| :--- | :---: | :--- |
| **Storage konfiguriert?** | **Ja** | Lokales Dateisystem-Speicherung|
| **Retention aktiviert?** | **Ja** | Löschung der Logs alle 7 Tage |
| **Persistenz aktiviert?** | **Ja** | Nutzung der Open-Stack Cinder-Default Volumes |
| **Authentifizierung aktiviert?** | **Nein** | Loki läuft nur intern im Cluster.|
| **ServiceMonitor für Prometheus aktiviert?** | **Ja** | Erreichbar unter /metrics. Scrapign alle 30 Sekunden |
| **Mehr als ein Replikat?** | **Nein** | Aufgrund des Deployment-Modus auf eine Replika beschränkt|

Loki wurde im SingleBinary-Modus (monolithische Architektur) deployt, bei dem alle Komponenten (Ingester, Querier, Distributor, Compactor etc.) in einem einzigen Prozess laufen. Der SingleBinary-Modus läuft mit einer Replica und nutzt ein 10 GiB großes Cinder-Volume (cinder-default) für die lokale Dateisystem-Speicherung. Als Index-Typ kommt TSDB (Time Series Database) mit täglicher Rotation zum Einsatz, basierend auf dem aktuellen Schema v13, das ab dem 01.01.2024 gültig ist. Die Retention-Period wurde auf 7 Tage (168h) konfiguriert, sodass ältere Logs automatisch gelöscht werden. Die Ingestion-Limits sind auf 10 MB/s normale Rate und 20 MB/s Burst-Rate gesetzt, mit maximal 1000 Zeitreihen pro Query. Die Authentifizierung ist deaktiviert (auth_enabled: false), da Loki nur intern im Cluster genutzt wird. Der Replication Factor beträgt 1, was für das Deployment im SingleBinary-Modus zwingend notwendig ist. Dadurch ist allerdings keine Datenredundanz vorhanden.

Für die Monitoring-Integration wurde ein ServiceMonitor aktiviert, der es Prometheus ermöglicht, Loki-Metriken zu scrapen. Der ServiceMonitor läuft im observability-Namespace mit einem Scrape-Intervall von 30 Sekunden und nutzt den /metrics-Endpoint auf dem http-metrics-Port. Durch das Label "release: kube-prometheus-stack" wird der ServiceMonitor automatisch von Prometheus erkannt.
Aufgrund des SingleBinary-Modus wurde die Replikaanzahl aller anderer Komponenten auf 0 gesetzt. Des Weiteren wurden viele nicht genutzte Funktionen auf false gesetzt, um Konflikte durch gesetzte Default-Werte im Helm-Chart zu vermeiden.  

## Problematiken
### Mircoservice Architektur - SimpleScalable

Ursprünglich war eine SimpleScalable-Architektur (Microservice-Modus mit separaten Read/Write/Backend-Komponenten) geplant, um bessere Verfügbarkeit und Skalierbarkeit zu erreichen. Diese Implementierung scheiterte jedoch an mehreren infrastrukturellen Limitierungen.

#### Volume-Limitierung
Das erste Problem war die Volume-Limitierung im OpenStack-Cluster: Das SimpleScalableSetup benötigt mindestens 3 Volumes, optimalerweise mehr als 5, um die stärken dieser Architektur nutzen zu können. Dies würde die Hälfte aller verfügbaren Volumes beanspruchen und wurde deswegen abgelehnt. 

#### Fehlendes Swift-Zertifikat für Authentifizierung
Das zweite und gravierendere Problem war die Swift-Storage-Problematik. Der OpenStack Swift Object Storage war nicht nutzbar, da die Swift-API HTTPS mit einem gültigen SSL/TLS-Zertifikat erfordert. Loki unterstützt keine unsichere HTTP-Verbindung zu Swift (es gibt kein "insecure: true" Flag o.ä. in der Konfiguration). Ohne gültige Authentifizierung über die Swift-API können keine Buckets für Loki-Chunks genutzt werden. Da Swift-Buckets für die Chunk-Speicherung in der SimpleScalable-Architektur zwingend erforderlich sind, musste auf die monolithische SingleBinary-Architektur mit lokalem Storage zurückgegriffen werden.

### Lösungen
Die SimpleScalable-Architektur könnte in Zukunft realisiert werden, wenn die infrastrukturellen Voraussetzungen erfüllt sind. Dazu gehört die Integration des Swift-Storage-Zertifikats in die Loki-Konfiguration (als Kubernetes Secret oder ConfigMap) und die Erhöhung der Cinder-Volumes in Open-Stack. Die Vorteile der SimpleScalable-Architektur wären beträchtlich: Separierte Komponenten für den Write-Pfad (Distributor, Ingester) und Read-Pfad (Querier, Query-Frontend) würden eine horizontale Skalierbarkeit einzelner Komponenten je nach Last ermöglichen. Die Fehlertoleranz wäre durch Redundanz deutlich besser, und Object Storage (Swift) würde eine kosteneffiziente, langfristige Log-Speicherung ermöglichen. Die Verfügbarkeit würde ebenfalls durch separate Backends erhöht. 