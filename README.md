# Cloud Services Colanode
Im Rahmen des Moduls `Cloud Services` wurde dieses Projekt von Georg, Tim, Johannes und Nico umgesetzt. In einem hochverfügbaren Kubernetes Cluster mit 3 Control- und 3 Worker-Nodes ist `Colanode` die zentrale Anwendung. `Colanode` ist eine Open-Source-Software um Notizen, Dateien, Datenbanken und Aufgaben zu verwalten und hat eine integrierte Chat Funktion. Es ist eine Alternative zu proprietärer Software wie `Notion` und `Slack`.

Genaure Informationen zu `Colanode`: [Colanode Webseite](https://colanode.com), [Colanode GitHub](https://github.com/colanode/colanode)

Rund um die zentrale Anwendung wurden unterstützende Dienste eingerichtet, welche im folgenden genauer erklärt werden.

## Funktionsweise und Architektur
Im Projekt wird GitLab für die Sourcecode-Verwaltung und als Backend für den Terraform State verwendet. Beim initialen Hochfahren der Infrastruktur mit Terraform werden die entsprechenden Objekte in OpenStack angelegt. Durch `cloud-init` Dateien für die Control- und Worker-Nodes werden diese entsprechend eingerichtet und verbinden sich zu einem Kubernetes Cluster. Es wird das Modul `kube-vip` verwendet und diesem eine zentrale Floating-IP zugewiesen, um das Cluster zu verwalten. Anschließend wird in einem Skript die `KUBECONFIG` Datei des Master-Nodes geholt und entsprechend auf die Floating-IP angepasst. Auch wird durch das Skript die Funktionsweise von Cinder Storage gewährleistet, sodass sich die Pods später Volumes in OpenStack reservieren können. Anschließend wird ein Namespace angelegt und darin ArgoCD installiert und eingerichtet. Dadurch werden alle folgenden Anwendungen automatisch von ArgoCD in den entsprechenden Namespaces installiert und verwaltet. Bei Änderungen an der Infrastruktur in GitLab sorgt ein GitLab Runner dafür, dass die Terraform Infrastruktur in OpenStack entsprechend angepasst wird. Der Runner läuft auf einem separaten Server der nicht durch Terraform verwaltet wird und arbeitet anhand einer definierten Pipeline.

![Architektur](./doku/architectur/architectur_v3.png "Architektur")

---

## Voraussetzungen
- Verbindung zum VPN der Hochschule oder dem Hochschulnetzwerk vor Ort
- auf dem lokalen Rechner muss helm, terraform und kubectl installiert sein
- auf dem lokalen Rechner müssen im Ordner `~/.ssh` die private ssh keys `id_cloudservices` und `cloud-services-argocd-key` liegen (Der Public key `id_cloudservices.pub` muss für den Remote Terraform State in GitLab Varibale liegen)
- die Datei `./terraform.tfvars` muss angelegt und korrekt ausgefüllt sein (Augrund des Remote Terraform States nicht mehr nötig, die Datei ist in GitLab als Variable hinterlegt)
- die Datei `./kubernetes/secrets/cloud.conf` muss angelegt und korrekt ausgefüllt sein

---

## Projekt ausführen
### Lokal ausführen
- im lokalen Terminal (VS Code) `terraform apply` ausführen und mit `yes` bestätigen
- Skript `./scripts/setup-cluster.sh` ausführen, Cloud Services Passwort eingeben (wie in OpenStack), warten und am Ende bei TLS `y` zum bestätigen eingeben

### Mit Remote TF State und GitLab Pipeline ausführen
- Änderungen in Terraform in GitLab in den Main branch pushen
- Der GitLab Runner auf dem separaten Server `CloudServ9-Services` baut anhand einer Pipelne die Infrastruktur mit Terraform in OpenStack
- Skript `./scripts/setup-cluster.sh` ausführen, Floting IP Adresse des Clusters eingeben , Cloud Services Passwort eingeben (wie in OpenStack), warten und am Ende bei TLS `y` zum bestätigen eingeben

---

## Umfang und Requirements

### Requirement 1. Application Development & Containerization
- Verantwortlicher Colanode: Georg
Colanode ist eine Slack and Notion Alternative und erleichtert als all-in-one Plattform die Zusammenarbeit und bietet als self-hostet System volle Kontrolle über das System. Die Anwedung wurde in einem Hochverfügbarkeitscluster aufgesetzt. Die größten Probleme enstanden durch die unübersichtliche Dokumentation der Awendung selbst und das damit verbundene Secret-Management für den Deployment-Prozess.

weitere Details: [colanode-deployment](doku/services/colanode.md)



### Requirement 2. Infrastructure as Code (Terraform)
- Verantwortlicher OpenStack: Nico
- Verantwortlicher AWS: Georg

    #### Infrastruktur in OpenStack
    Zunächst wurde das zur verfügung gestellte Repository ([terraform-openstack-rke2](https://github.com/srieger1/terraform-openstack-rke2)) analysiert und ein funktionierendes minimalbeispiel daraus erstellt. Dieses Projekt nutzt also nicht das bestehende Repo, sondern es wurde von grundauf neu zusammengebaut. Um die Haupt Terraform Datei `main.tf` übersichtlicher zu halten wurden die `variables`, `secgroup` und `outputs` ausgelagert. Für sensible Daten wurde anfangs eine `.tfvars` Datei verwendet, diese ist jedoch nicht mehr nötig, seitdem der Terraform State in GitLab migriert wurde und die Variablen dort hinterlegt sind. Die Struktur der Control- und Worker-Nodes wurde in ein Terraform Modul ausgelagert, welches in der Hauptdatei verwendet wird, sodass sich der Code nicht doppelt. Die Nodes werden anhand von `cloud-init` Dateien eingerichtet und verbinden sich so zu einem Cluster. Zudem wird das Modul `kube-vip` verwendet, um eine zentrale und hochverfügbare Schnittstelle mit einer Floating-IP ins Cluster zu bieten. Zudem wird durch Cinder sichergestellt, dass die Pods benötigte Volumes in OpenStack reservieren können.

    #### Infrastruktur in AWS
	Ein Teil der Infrastruktur wurde auf AWS ausgelagert. Hier wurde ein Amazon S3 Bucket erstellt, der als Ablage für Backups dient. Da mit dem AWS Learner Lab gearbeitet wurde, war das Credential-Handling durch die sich alle 4 Stunden ändernden Credentials eine Herrausforderung. Diese Informationen können jedoch elegant durch ein Terraform-Script und Kubernetes-Secrets an das Backup-Tool übergeben werden.
	
    Eine detailiertere Dokumentation befindet sich hier: [Dokumentation Backup und AWS S3](doku/services/velero.md)

### Requirement 3. Orchestration (Kubernetes)
- Verantwortlicher: Alle

    Die Orchestration mit Kubernetes wurde durch eine Installation von ArgoCD abstrahiert. Dieses Tool kümmert sich im Rahmen des CI/CD um die automatisierte Deployments von Pots. Für die Ausfallsicherheit wurden in Terraform 3 Control-Nodes und 3 Worker-Nodes definiert. Diese werden von einem setup-script (/sricpts/setup-cluster.sh) korrekt initialisiert und mit nötige Komponenten wie ArgoCD und virtuellen IP-Adressen ausgestattet.

    **Probleme:**
    - [MTU-Probleme](doku/services/mtu_problems.md)

### Requirement 4. CI/CD Pipeline
- Verantwortlicher CI/CD: Nico
- Verantwortlicher Secrets Management: Georg

    #### CI/CD Pipeline
    ##### GitLab
    GitLab Dient in diesem Projekt unter anderem als Remote Backend für den Terraform State der Infrastruktur. Zusätzlich wurde eine Deployment Pipeline mit einem GitLab Runner eingerichtet. Der Runner läuft auf dem Server `cloudServ9-Services`welcher manuell in OpenStack eingerichtet wurde und nicht von Terraform verwaltet wird. Sobald ein neuer Commit im GitLab Repository erkannt wird startet die Pipeline des Runners. Die Pipeline hat drei Stages, `check`, `plan` und `apply`. Diese entsprechen den Terraform Befehlen `validate`, `plan` und `apply`. Erkennt der Runner Änderungen an der Infrastruktur passt er diese in OpenStack entsprechend an.
    
    Eine detailiertere Dokumentation befindet sich hier: [Dokumentation Terrafrom State und GitLab Runner](doku/services/gitlab-runner-tf-state.md)

    ##### ArgoCD
    Wie bereits erwähnt wird ArgoCD in dem Skript `setup-cluster.sh` installiert und eingerichtet. Dabei werden ArgoCD die Projektdatei `argocd-project.yaml` und Root App Datei `argocd-root-app.yaml`. Darin sind die Namespaces definiert in denen ArgoCD Anwendungen installieren darf und auf welches Repository er schauen soll. Dadurch werden alle weiteren in diesem Projekt verwendeten Anwendungen von ArgoCD installiert und verwaltet. Bei Änderungen in Gitlab an den Konfigurationsdateien der Dienste setzt ArgoCD diese Änderungen direkt um. Dadurch ist GitLab die `Single Source of Truth`.

    #### Secrets Management
	Für den Umgang mit sensiblen Daten im Cluster haben wir verschiedene Ansätze abgewogen. Während native Kubernetes-Secrets aufgrund fehlender Verschlüsselung (nur Base64) nicht sicher in Git gespeichert werden dürfen, sind professionelle Vault-Lösungen zwar hochsicher (z. B. durch Passwort-Rotation), aber für diesen Kurs unverhältnismäßig komplex in der Konfiguration. Wir haben uns deshalb für **Sealed Secrets** entschieden: Es löst das Sicherheitsproblem durch asymmetrische Verschlüsselung effizient und ermöglicht einen sauberen GitOps-Workflow, ohne den Fokus von den eigentlichen Lernzielen durch unnötigen administrativen Aufwand abzulenken.
    Eine detailiertere Dokumentation befindet sich hier: [Dokumentation sealed-secrets](doku/services/sealed-secrets.md)

### Requirement 5. Monitoring & Observability
- Verantwortlicher Prometheus: Johannes
- Verantwortlicher Loki/Promtail: Tim
- Verantwortliche Grafana: Tim & Johannes


    #### Monitoring
    ##### Prometheus - Metrik & Alerting
    Prometheus bildet den Kern des Monitorings und sammelt Zeitreihendaten über das Pull-Verfahren (Scraping) ein. Wir nutzen den kube-prometheus-stack, der via Helm und ArgoCD im Namespace observability verwaltet wird.
    - Targets: Über unsere ServiceMonitore / PodMonitore werden Cluster-Komponenten (Nodes, Kubelet) sowie die Applikation colanode überwacht.
    - Visualisierung: Zur detaillierten Analyse wurden zwei spezialisierte Community-Dashboards via ID implementiert und als "Dashboards-as-Code" (ConfigMaps) eingerichtet. ID 15760 (Kubernetes / Views / Global): Bietet eine High-Level-Übersicht über den gesamten Cluster-Status. ID 15758 (Kubernetes / Views / Pods): Ermöglicht tiefgreifende Einblicke in die Performance und Ressourcennutzung auf Pod-Ebene.
    - Storage: Für die Datensciherung wurde Persistent Volume (50Gi) mit einer Aufbewahrungsfrist von 10 Tagen konfiguriert.
    - Alerting: Unser integrierter Alertmanager ist mit Slack verknüpft. Alarme werden label-basiert geroutet: Kritische Infrastrukturfehler landen im globalen Monitoring-Kanal, während Applikations-Fehler (z. B. aus dem Namespace colanode) gezielt an die entsprechenden Teams geleitet werden. 
    
    Die ganze Dokumentation ist unter [Dokumentation kube-prometheus](doku/services/kube-prometheus-stack-values.md) verfügbar. 


    #### Logging
    ##### Promtail - Log Collector
    Promtail fungiert als Log Collector im Cluster und läuft als Daemonset auf jedem Kubernetes-Node. Dadurch ist es in der Lage die Logs von allen Pods cluster-weit zu aggregieren und an Loki weiterzuleiten. Nähere Informationen zu konfiguration von Promtail befinden sich in der ausführlichen [Promtail-Dokumentation](doku/services/promtail.md).

    ##### Loki - Log-Management
    Loki wurde als zentrales Log-Management-Werkzeug deployt. Es sammelt zentral alle von Promtail zugeschickten Logs aus alle Pods im Cluster. Diese können z.B. von Grafana abgerufen werden und ermöglichen so eine Überwachung aller Podlogs. Loki wurde in der monolithischen Architektur `SingleBinary` deployt, da es Schwierigkeiten mit dem Deployment der mikroservice Architektur `SimpleScalable` gab. Nähere Information dazu befinden sich in der ausführlichen [Loki-Dokumentation](doku/services/loki.md).
        
    ---

    #### Visualisierung
    ##### Grafana
    Grafana wurde als Dashboard für Logs und Metriken deployt. Es sind zwei Datasources vorkonfiguriert: Prometheus als Standard-Datasource für Metriken und Loki für Logs. Beide nutzen Proxy-Zugriff über den Grafana-Server. Pre-configured Dashboards werden über ConfigMap bereitgestellt und werden automatisch beim Start geladen. Der Grafana-Service ist als NodePort auf Port 32323 konfiguriert, wodurch direkter Zugriff auf Grafana über `http://<node-ip>:32323` ohne Ingress möglich ist. Weitere Informationen befinden sich in der [Grafana-Dokumentation](doku/services/grafana.md).

### Bonus 6. Auto-Scaling
- Verantwortlicher: Tim 

    Für die automatische Skalierung der Colanode-Anwendung wurde ein Horizontal Pod Autoscaler (HPA) implementiert. Dieser skaliert auf Basis der CPU-Nutzung der Colanode Pods die Anzahl der Replikas für Colanode und ermöglicht dadurch eine horziontale Skalierung der Applikation, insofern mehr Leistung benötigt wird.  Weitere Informationen befinden sich in der [Horizontalen-Skalierungs-Dokumentation](doku/services/horizontal_scaling.md).

### Bonus 7. High Availability & Self-Healing
- Verantwortlicher: Johannes

    Zur Gewährleistung der Hochverfügbarkeit und Selbstheilung innerhalb des Clusters wurden folgende Mechanismen implementiert:
    - ArgoCD Self-Healing: ArgoCD überwacht permanent den Zustand im Cluster gegen das Git-Repository. Manuelle Änderungen werden automatisch überschrieben, und gelöschte Ressourcen werden sofort neu erstellt.
    - Node-Resilienz: Durch die Verteilung der Pods über mehrere Worker-Nodes bleibt die Applikation bei Ausfall eines einzelnen Knotens verfügbar.
    - ReplicaSets & Health Checks: Für die Applikations-Pods wurden Liveness- und Readiness-Probes definiert. Defekte Container werden von Kubernetes automatisch neu gestartet, während Traffic nur an "gesunde" Pods geleitet wird.


### Bonus 8. Backup & Disaster Recovery
**Velero:**
Velero ist der De-facto-Standard für Disaster Recovery in Kubernetes. Es sichert:

- Cluster-Ressourcen: Kubernetes API-Objekte (Deployments, Services, ConfigMaps) werden als JSON/YAML exportiert.
- Persistente Daten: Volumes werden entweder über File-System-Backup (Restic/Kopia) oder native Snapshots gesichert. Die Daten landen zentral in einem Object Storage (S3).

**Stash:**
Stash ist ein Kubernetes-Operator von AppsCode, der speziell für Restic-basierte Backups entwickelt wurde.

- Funktionsweise: Nutzt Custom Resource Definitions (CRDs), um Backups pro Applikation zu definieren.

- Fokus: Stark bei Datenbank-Dumps und spezifischen App-Sicherungen, bringt aber durch viele CRDs eine höhere Komplexität in die Verwaltung.

**CSI Snapshotting:**
Das Container Storage Interface (CSI) ermöglicht native Snapshots auf Storage-Ebene (z. B. OpenStack Cinder, AWS EBS).

- Vorteil: Sehr schnell ("Crash-Consistent"), da das Storage-System den Snapshot erstellt.
- Nachteil: Sichert nur die Festplatte (Block Storage), nicht aber die zugehörigen Kubernetes-Objekte (YAMLs), die zum Wiederherstellen der Applikation nötig sind.

**Entscheidung: Warum Velero?:**

Wir haben uns für Velero entschieden, da es eine Komplettlösung bietet.

- Alles-in-einem: Es sichert beides – die Konfiguration (YAMLs) und die persistenten Daten.
- Flexibilität: Velero kann CSI-Snapshots orchestrieren oder (wie in unserem Setup) via node-agent (Restic/Kopia) dateibasierte Backups machen, was uns unabhängig vom darunterliegenden Storage-Provider macht.
- Einfachheit: Ein CLI-Tool für Backup & Restore, ideal für den Lernkontext und CI/CD-Pipelines.

Eine detailiertere Dokumentation befindet sich hier: [Dokumentation Velero](doku/services/velero.md)

---

## Nützliche Befehle

### Terraform Befehle
- Initialisieren: `terraform init`der nach änderungen `terraform init -upgrade`
- Auf Korrektheit prüfen: `terraform validate`
- Planen: `terraform plan`
- Ausführen: `terraform apply`
- Löschen: `terraform destroy`

### Helm Befehle
- Abhängigkeiten updaten (im Verzeichnis des Helm Charts): `helm dependency update`
- Deployment updaten: z.B. `helm upgrade --install colanode ./kubernetes/helm-charts/colanode-0.2.0/ -f ./kubernetes/helm-values/colanode-values.yaml`

### Kubectl Befehle
- Secrets für einen Namespace anzeigen: `kubectl get secrets -n colanode`
- Beschreibung und Events für einen Pod anzeigen: z.B. `kubectl describe pod colanode-6956f84665-f7cmg -n colanode`
- Logs für Pod anzeigen: z.B. `kubectl logs -n colanode colanode-postgresql-0`
- Secret anzeigen: z.B. `kubectl get secret colanode-postgresql -n colanode -o jsonpath="{.data.postgres-password}" | base64 --decode`

---

## Infos zu bekannten Problemen
- Es kann nach dem `terraform apply`in paar Minuten dauern, bis man eine ssh Verbindung zur vip floating ip bzw. zum Bootstrap Node herstellen kann
- Wenn man am Anfang ein `kubectl get nodes`acht, taucht nur ein Control Node auf, die anderen bauchen ein paar Minuten und registrierene sich dann automatisch
- ArgoCD neustarten wenn er Daten nicht lesen kann: `kubectl -n argocd rollout restart deployment argocd-repo-server`