Beim Backup wurde sich für ein File-Level-Backup entschieden, da dieses kampatibler ist (funktioniert quai überall). Hingegen die Cloud-Native Scnapshots müssen richtig eingerichtet sein und brauchen im Falle von openStack plugins. Es ist bekannt, dass diese Methode Ressourcenintensiver und nicht der empfohlene Weg ist.

Annotations als Weg für File-Level-Backup:
Die Annotationen sind eine Art Schalter, die den Verlero-Agenten auffordern das entsprechende Volume zu mounten und Datei für Datei zu sichern. Ohne diese Annotationw würde verlero nur den "Bauplan" des Clusters (YAML-Dateien) kopieren und den PVC (Gutschein für Festplatte). Beim Restore würde alles nach Bauplan aufgebaut werden und der Gutschein eingelöst werden, allerdings ist diese Platte dann neu und leer.

Annotations sind eine Art Aufkleber/Notizzettel die von Kubernetes ignoriert werden, aber hierfür von externen Werkzeugen wie velero verwendet werden.

Beispiel:
kubectl annotate -n colanode deployment/colanode backup.velero.io/backup-volumes=data --overwrite

    kubectl annotate: "Hallo Kubernetes, ich möchte eine Notiz an ein Objekt kleben."

    -n colanode: "Suche im Namespace colanode..."

    deployment/colanode: "...nach dem Objekt vom Typ Deployment mit dem Namen colanode."

    backup.velero.io/backup-volumes (Der Key): Das ist der Name der Variable. Das ist kein Zufallstext, sondern Velero ist so programmiert, dass es exakt nach diesem Text sucht. Wenn du hier einen Tippfehler machst (z.B. backup-volume ohne s), ignoriert Velero es, weil es den Aufkleber nicht erkennt.

    =data (Der Value): Das ist der Wert, den du setzt. Hier sagst du Velero: "Das Volume, das du sichern sollst, heißt in meiner YAML data".

    --overwrite: "Falls da schon eine Notiz mit diesem Key klebt, überschreibe sie mit der neuen Information." (Ohne das meckert kubectl, wenn schon eine Annotation da ist).
	
	
AAACHTUUUUNG:
Manchmal heißen die storage namen anders, das kann man mit folgendem Befehl herausfinden:
	kubectl get pod -n colanode POD_NAME -o jsonpath='{.spec.volumes[*].name}'
	
Ausgabe: 
	storage-data kube-api-access-8sqv4 // also ist der Storage Name: "storage-data"
	
Testen:
kubectl get pods -n colanode // da stehen dann die Pot-Namen
kubectl describe pod -n colanode <PotName> | grep "backup.velero.io"
Annotations:      backup.velero.io/backup-volumes: data  //gewünschtes Ergebnis

# Schritt 1 (nur wenn nicht in values datei hinterlegt!)
## Volume Name finden (nur PVCs)
kubectl get pod -n colanode -l app=colanode -o jsonpath='{.items[0].spec.volumes[?(@.persistentVolumeClaim)].name}'

## Deployment annotieren (sicherer als Pod) - Beispielname "data"
kubectl annotate -n colanode deployment/colanode backup.velero.io/backup-volumes=data --overwrite

# Schritt 2
## Backup
velero backup create backups-s3-1 --include-namespaces colanode --wait

## Soft-Check (Status Completed?)
velero backup describe backups-s3-1 --details | grep "Phase"

## Hard-Check (Volume Backup vorhanden?)
velero backup describe backups-s3-1 --details | grep "Pod Volume Backups" -A 5
! Hier muss stehen: "Phase: Completed"

# Schritt 3
- ArgoCD auto-Sync deaktivieren

kubectl delete namespace colanode

# Schritt 4
velero restore create --from-backup backups-s3-1 --wait

# Scritt 5
ArgoCD auto-sync wieder einschalten

kubectl delete pvc valkey-data-colanode-redis-primary-0 -n colanode --force --grace-period=0


# Infos
- wenn learner Lab endet, einfach neu terraform apply machen


# Befehle
kubectl get svc -n colanode // für Port
kubectl get pvc -n colanode
kubectl delete pvc --all -n colanode

kubectl port-forward -n colanode service/colanode 5000:3000