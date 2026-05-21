## ArgoCD & Kubernetes
Die Applikation wird durch ArgoCD in einem eigenen Namespace namens "velero" deployed. Die Konfiguration für die ArgoCD-Applikation ist unter "kubernetes/argocd-apps" zu finden.

| Einstellung | Status (Ja/Nein) | Detail |
| :--- | :---: | :--- |
| **Automatischer Sync** | **Ja** | Änderungen im Git werden sofort gepusht. |
| **Selbstheilung (SelfHeal)** | **Ja** | Korrigiert Drift zwischen Cluster und Git. |
| **Ressourcen löschen (Prune)** | **Ja** | Entfernt gelöschte Git-Objekte im Cluster. |
| **Namespace-Erstellung** | **Ja** | Erstellt `velero` Namespace automatisch. |
| **Externe Values genutzt** | **Ja** | Nutzt `velero-values.yaml` via Pfad-Referenz. |
| **Ziel-Cluster** | **Lokal** | Installiert im lokalen Cluster (`kubernetes.default`). |

## Helm Values
| Einstellung | Status (Ja/Nein) | Detail / Wert |
| :--- | :---: | :--- |
| **Externe Credentials?** | **Ja** | Nutzt Secret `cloud-credentials`. |
| **Kubectl Image Fix?** | **Ja** | Nutzt `bitnamilegacy/kubectl:1.33.4`. |
| **S3 Bucket korrekt?** | **Ja** | `velero-backup-cloudserv9-fulda`. |
| **Cloud Provider** | **AWS** | (Wird oft für S3-kompatible Speicher genutzt). |
| **Snapshots aktiv?** | **Nein** | `snapshotsEnabled: false` (Nur YAML-Backups). |
| **Node-Agent aktiv?** | **Ja** | Für Filesystem-Backups (Restic/Kopia). |
| **Privilegierter Modus?** | **Ja** | Agent hat Zugriff auf Pod-Volumes. |
| **AWS Plugin geladen?** | **Ja** | Init-Container `v1.8.0` ist konfiguriert. |

Achtung: Für kubectl wird das Repository von bitnamilegacy verwendet. Es ist vorgekommen das eine Version nicht mehr Verfügbar war. Hierfür kannn man auf die Website von Dokerhub die verfügbaren Versionen nachlesen.

## Backup Ablage
Velero basiert nativ auf API-Schnittstellen für die Datensicherung. Da das Cluster auf OpenStack betrieben wird, für das lediglich Community-Plugins zur Verfügung stehen, wurde zur Steigerung der Stabilität und Reproduzierbarkeit die Nutzung von Amazon S3 als Backup-Speicher gewählt. Dies entspricht dem „Recommended Way“ von Velero und minimiert Inkompatibilitäten.
Die Herausforderung: Dynamische Credentials

Eine besondere Hürde stellte die Nutzung des AWS Learner Labs dar. Da die dort vergebenen Zugriffsberechtigungen (Access Keys & Session Tokens) regelmäßig ablaufen und sich ändern, mussten diese Informationen dynamisch und zuverlässig in das Kubernetes-Cluster übertragen werden, damit Velero kontinuierlich Zugriff auf den S3-Bucket behält.
Implementierung via Terraform

Zur Automatisierung dieses Prozesses wurde im Verzeichnis terraform-amz-s3 eine Lösung implementiert, die sowohl die Infrastruktur als auch die Authentifizierung innerhalb des Clusters bereitstellt.

### 1. Provider-Konfiguration: Zunächst werden die (manuell im Terraform-Secret hinterlegten) temporären AWS-Credentials definiert:
Terraform

provider "aws" {
  region     = "us-east-1"
  access_key = var.aws_access_key_id
  secret_key = var.aws_secret_access_key
  token      = var.aws_session_token
}

### 2. Synchronisierung ins Kubernetes-Cluster
Der entscheidende Schritt ist die automatische Erstellung eines Kubernetes-Secrets. Terraform injiziert die aktuellen AWS-Daten direkt in das Format, welches das Velero-Plugin erwartet:

	resource "kubernetes_secret" "velero_credentials" {
	metadata {
		name      = "cloud-credentials"
		namespace = "velero"
	}

	data = {
		cloud = <<EOT
	[default]
	aws_access_key_id=${var.aws_access_key_id}
	aws_secret_access_key=${var.aws_secret_access_key}
	aws_session_token=${var.aws_session_token}
	EOT
	}
	}
	
Durch diese Lösung muss lediglich terraform, nach einer Änderung von Credentials in der terraform variables Datei, ausgeführt werden und velero erhält automatisch die benötigten Informationen.

## Testen
1. Daten schreiben & prüfen:<br>
kubectl exec -it -n test-app deployment/nginx -- sh -c "echo 'Daten aus OpenStack' > /usr/share/nginx/html/index.html"
kubectl exec -it -n test-app deployment/nginx -- cat /usr/share/nginx/html/index.html

2. Backup erstellen:<br>
velero backup create test-fsb-1 --include-namespaces test-app --wait

3. Validierung (WICHTIG: Prüfe Sektion "Pod Volume Backups: Completed"):<br>
velero backup describe test-fsb-1 --details

    Troubleshooting: Falls Pod Volume Backups fehlt, muss das Volume explizit annotiert werden: kubectl annotate pod -n test-app -l app=nginx backup.velero.io/backup-volumes=<VOL_NAME_FROM_SPEC> --overwrite

Recovery

1. Disaster simulieren:<br>
kubectl delete namespace test-app

2. Restore durchführen:<br>:
velero restore create --from-backup test-fsb-1 --wait

3. Datenverifizierung (Muss "Daten aus OpenStack" ausgeben):<br>
kubectl get pods -n test-app -w
kubectl exec -it -n test-app deployment/nginx -- cat /usr/share/nginx/html/index.html

Erweiterter Visualisierungs-Test

Erstellt eine HTML-Statusseite für visuelle Tests im Browser und sichert den neuen Stand.

	´´´
	kubectl exec -it -n test-app deployment/nginx -- sh -c "cat <<EOF > /usr/share/nginx/html/index.html
	<!DOCTYPE html><html><head><style>body{font-family:sans-serif;display:flex;justify-content:center;align-items:center;height:100vh;background:#f0f2f5}.card{background:white;padding:2rem;border-radius:10px;text-align:center;box-shadow:0 10px 25px rgba(0,0,0,0.1);border-top:10px solid #10b981}</style></head><body><div class='card'><h1>Restore Erfolgreich</h1><p>Quelle: OpenStack ➔ Ziel: AWS S3</p></div></body></html>
	EOF"
	´´´

neus Backup:
velero backup create test-fsb-3 --include-namespaces test-app --wait
kubectl port-forward -n test-app deployment/nginx 8085:80

## Probleme
Die Übergabe der AWS-Dateien war Anfangs unintuitiv und brauchte mehrere Versionen der Terraformdatei.

# Backup der Anwendung Colanode
Das Anwendung wird mit File-Level-Backup gesichtert. Diese Vorgehensweise ergibt sich durch nicht native Unterstüzung von OpenStack für Snpashots. 

Hierfür müssen die Datenablagen, welche von velero gesichert werden sollen, mit einer bestimmten und wie im folgenden dargestellten gleichbenannten annotation versehen werden. 

	kubectl annotate pod -n test-app -l app=nginx backup.velero.io/backup-volumes=my-vol --overwrite

Annotations werder von Kubernetes ignoriert und helfen anderen Anwendungen eine Art Label darzustellen. Diese Annotation wird von velero verwendet, um die zu sicherenden Datenablagen zu klassifizieren.

Ablauf eines Backups:<br>
1. velero backup create test-fsb-2 --include-namespaces test-app --wait
2. velero backup describe test-fsb-2 --details

Das Backup der Anwendung hat nur teilweise funktionert. Zum einen konnten Daten der Anwendung und der Datenbank auf den S3 Bucket gespeichert werden. Zum anderen konnte kein restore erfolgreich durchgeführt werden.

	velero restore create --from-backup test-fsb-2 --wait

## Probleme
m Rahmen der Qualitätssicherung wurde ein vollständiger Disaster Recovery Zyklus für den Namespace colanode durchgeführt. Ablauf:

- Erstellung eines Backups (colanode-backup-1) mittels Velero.
- Simulation des Datenverlusts durch Löschung der Ressourcen (delete-colanode.sh).
- Wiederherstellung durch velero restore.

**Fehlerbild (Observation):**<br>
Nach dem Restore-Vorgang befindet sich die Anwendung nicht im funktionstüchtigen Zustand.
- PostgreSQL: Läuft (Running) – Wiederherstellung vermutlich korrupt.
- Redis: Hängt dauerhaft im Status Pending.
- Colanode App: Stürzt wiederholt ab (CrashLoopBackOff / Error).

**Technische Analyse:**<br>
Das Problem liegt in einer Abhängigkeitskette, die durch fehlendes Storage ausgelöst wird:
- Ursache (Root Cause): Der Persistent Volume Claim (PVC) für Redis (valkey-data-colanode-redis-primary-0) verbleibt im Status Pending.
<br>Folgefehler: Da der PVC nicht Bound ist, kann der Redis-Pod nicht starten (Pending).
- Applikations-Crash: Die Hauptanwendung (colanode) startet, versucht sich mit Redis zu verbinden, scheitert (da Redis nicht läuft) und beendet sich (CrashLoop).

**Lösungsansätze:**
Manuelle Bereinigung: Prüfen, ob verwaiste Persistent Volumes (PVs) im Cluster existieren, die manuell gelöscht werden müssen (kubectl get pv), bevor der Restore erneut versucht wird.

StorageClass Check: Überprüfung der StorageClass cinder-default auf Verfügbarkeit im OpenStack-Backend.

Backup-Integrität: Prüfen, ob das Redis-Volume im Backup tatsächlich enthalten war (im Log waren nur 2 "Pod Volume Backups" gelistet – Redis fehlte eventuell in der Restic/Kopia-Sicherung). Ggf. Annotation am Redis-Pod ergänzen.