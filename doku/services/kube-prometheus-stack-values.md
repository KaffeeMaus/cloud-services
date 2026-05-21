# Dokumentation prometheus-stack
Wir setzen setzen Prometheus im Rahmen des Observability-Stacks ein, um Cluster-Metriken, Node-Metriken und Applikations-Metriken zu sammeln. 
Der Stack wird über ArgoCD in einem eigenen Namespace observability deployed.

## ArgoCD & Kubernetes
Prometheus wird als Teil des kube-prometheus-stack via Helm-Chart aus dem Repository deployed. 
Die Konfiguration erfolgt über die entsprechenden Helm Values, die im Git-Repository unter kubernetes/helm-charts abgelegt sind.

| Einstellung | Status (Ja/Nein) | Detail |
| :--- | :---: | :--- |
| **Automatischer Sync** | **Ja** | Änderungen im Git werden sofort gepusht. |
| **Selbstheilung (SelfHeal)** | **Ja** | Korrigiert Drift zwischen Cluster und Git. |
| **Ressourcen löschen (Prune)** | **Ja** | Entfernt gelöschte Git-Objekte im Cluster. |
| **Namespace-Erstellung** | **Ja** | Erstellt `Observability` Namespace automatisch. |

## Helm Values
| Einstellung | Status (Ja/Nein) | Detail / Wert |
| :--- | :---: | :--- |
| **Prometheus aktiviert?** | **Ja** | Teil des kube-prometheus-stack. |
| **Service-Typ** | **NodePort** | Aktuell auf NodePort konfiguriert, Port z. B. 30090
| **Storage / Retention** | **Ja** | 50Gi PVC, 10d Retention für Metriken. |
| **Ressourcen-Limits** | **Ja** | 500m CPU / 2Gi RAM, Limits: 2000m CPU / 4Gi RAM. |
| **ServiceMonitors & PodMonitors aktiv?** | **Ja** | Überwachen interne K8s-Komponenten und Applikations-Pods |
| **Scrape-Interval** | **Ja** | 30s Standard, kann pro Endpoint angepasst werden |

Achtung: Prometheus überwacht nicht automatisch alle Pods, sondern nur diejenigen, die über ServiceMonitor oder PodMonitor definiert sind. 

## Überwachte Komponenten
Prometheus ist über einen NodePort (32324) erreichbar und überwacht folgende Namespaces:

- observability
- argocd
- kube-system
- velero
- colanode

Grafana ist über einen separaten NodePort (32323) verfügbar und als Datenquelle mit Prometheus verbunden.

## Alert-Manager
Der Alertmanager ist die zentrale Instanz für das Alarm-Handling. Er empfängt Alarme von Prometheus, gruppiert diese und leitet sie an unseren definierte Empfänger Slack weiter.Slack ist eine cloudbasierte Kommunikationsplattform für Teams, die den Austausch über thematische Kanäle, Direktnachrichten sowie die Integration externer Dienste ermöglicht. In diesem Dienst wird Slack als Benachrichtigungssystem genutzt, um Alerts über eine Web-API zentral und in Echtzeit bereitzustellen. Bilder sind auch unter images eingefügt. 

- Gruppierung : Alarme werden nach alertname, namespace und severity zusammengefasst, um Nachrichtenfluten bei Großstörungen zu verhindern.
- Intervalle : group_wait: 30s (Puffer für Erstalarm), group_interval: 5m (Wartezeit für neue Alarme in einer Gruppe), repeat_interval: 12h (Erinnerung bei dauerhaften Fehlern).
- Receiver (Slack) : Integration via Incoming Webhooks. Es bestehen separate Anbindungen für Infrastruktur- und Applikations-Alarme.

## Funktionsweise & Routing
Die Konfiguration erfolgt über die kube-prometheus-stack-values.yaml im Bereich Alert-Manager. 
Wir nutzen ein label-basiertes Routing, um Alarme gezielt an die richtigen Empfänger zu steuern.

## Benachrichtigungskanäle
Infrastruktur & Kritisch (Prometheus-Ebene): Alle Alarme mit dem Label severity: critical oder aus System-Namespaces (kube-system, velero) landen im zentralen Monitoring-Kanal.
Applikations-Spezifisch : Alarme aus dem Namespace colanode werden direkt an den Team-Kanal weitergeleitet, um die Reaktionszeit der Entwickler zu verkürzen.
 
## Alerting via Grafana
Zusätzlich zum Prometheus-Alerting nutzen wir Grafana Alerting für visuelle Schwellenwerte direkt aus den Dashboards. In Grafana ist ein separater Slack-Webhook hinterlegt. Über das Label priority: high in der Grafana-UI werden gezielte Dashboards-Alarme in einen dedizierten Slack-Kanal (#grafana-alerts) umgeleitet.

## Problematiken
### Colanode-Applikation
Die Colanode-Applikation selbst exportiert keine nativen Prometheus-Metriken über einen /metrics Endpoint. Das Monitoring erfolgt ausschließlich über Kubernetes-Ressourcen-Metriken (CPU, Memory, Network, Pod-Status).

### Kubernetes Control Plane (etcd, Scheduler, etc.)
Diese Komponenten werden im aktuellen Setup nicht nativ überwacht (in values.yaml deaktiviert). Grund: In einer Managed- oder Restricted-Umgebung sind diese Dienste oft nur via MTLS (Zertifikate) erreichbar oder an das Localhost-Interface des Master-Nodes gebunden. Ein Zugriff ohne tiefe Eingriffe in die Cluster-Konfiguration ist daher nicht möglich.

## Verbesserungen
Da das Standard-Helm-Chart der Applikation keinen integrierten ServiceMonitor anbot (oder dieser inkompatibel war), müsse ein manuelles ServiceMonitor-Manifest erstellt werden. In der kube-prometheus-stack-values ist die Webapi für Slack ist aktuell noch im Klartext und müsste noch zu den Secrets hinzugefügt werden. 