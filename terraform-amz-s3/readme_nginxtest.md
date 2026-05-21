kubectl get pods -n velero

# Erstellt einen Namespace und einen Nginx mit PVC
kubectl get pods -n test-app -w

# Schreibe Testdaten in den Container
kubectl exec -it -n test-app deployment/nginx -- sh -c "echo 'Daten aus OpenStack, bereit für AWS' > /usr/share/nginx/html/index.html"

# Optional: Kontrolle
kubectl exec -it -n test-app deployment/nginx -- cat /usr/share/nginx/html/index.html

# Backup starten (velero Client nötig)
velero backup create test-fsb-1 --include-namespaces test-app --wait

# Soft-Check
velero backup describe test-fsb-1 --details

Steht ganz oben Phase: Completed? (Grün)

    Scrolle ganz nach unten. Siehst du einen Abschnitt Pod Volume Backups (oder Restic/Kopia Backups)?

        Dort muss stehen: Completed (oder 1 of 1 done).

        ⚠️ Wichtig: Wenn dieser Abschnitt fehlt, hat er nur die Konfiguration (YAML), aber nicht die Daten gesichert!
		
## Manchmal funktionert der Automatismus nicht
1. Den "internen" Namen des Volumes herausfinden
(WICHTIG: Das ist NICHT der Name des PVCs, sondern der Name unter 'volumes' im Pod-Spec!)

kubectl get pod -n DEIN_NAMESPACE -l app=DEINE_APP -o jsonpath='{.items[0].spec.volumes[*].name}'
 -> Output merken, z.B. "my-vol" oder "data"

2. Das Tag (Annotation) auf den Pod kleben
Syntax: backup.velero.io/backup-volumes=<NAME_AUS_SCHRITT_1>

kubectl annotate pod -n DEIN_NAMESPACE -l app=DEINE_APP backup.velero.io/backup-volumes=NAME_AUS_SCHRITT_1 --overwrite

# 3. Kontrollieren, ob das Tag sitzt
kubectl describe pod -n DEIN_NAMESPACE -l app=DEINE_APP | grep "backup.velero.io/backup-volumes"
		
# Hardcore Check - löschen
## Zum anschauen
kubectl port-forward -n test-app deployment/nginx 8085:80

kubectl delete namespace test-app

kubectl apply -f test-app.yaml

velero restore create --from-backup test-fsb-2 --wait

## Beobachte die Pods im neuen Namespace
kubectl get pods -n test-app -w

kubectl exec -it -n test-app deployment/nginx -- sh -c "cat <<EOF > /usr/share/nginx/html/index.html
<!DOCTYPE html>
<html>
<head>
    <title>Velero Multi-Cloud Demo</title>
    <style>
        body { font-family: 'Segoe UI', Tahoma, Geneva, Verdana, sans-serif; background-color: #f0f2f5; display: flex; justify-content: center; align-items: center; height: 100vh; margin: 0; }
        .card { background: white; padding: 3rem; border-radius: 20px; box-shadow: 0 10px 25px rgba(0,0,0,0.1); text-align: center; border-top: 10px solid #3b82f6; }
        h1 { color: #1e293b; margin-bottom: 0.5rem; }
        .status-badge { background: #10b981; color: white; padding: 0.5rem 1rem; border-radius: 50px; font-weight: bold; display: inline-block; margin: 1rem 0; }
        .cloud-info { display: flex; justify-content: space-around; margin-top: 2rem; gap: 20px; }
        .source { color: #f59e0b; font-weight: bold; }
        .target { color: #ec4899; font-weight: bold; }
        .footer { margin-top: 2rem; font-size: 0.8rem; color: #94a3b8; }
    </style>
</head>
<body>
    <div class='card'>
        <h1>Velero Backup & Recovery</h1>
        <div class='status-badge'>✅ DATEN WIEDERHERGESTELLT</div>
        <p>Diese Datei hat den Hardcore-Test überlebt!</p>
        <div class='cloud-info'>
            <div>Quelle: <span class='source'>OpenStack</span></div>
            <div>➔</div>
            <div>Ziel: <span class='target'>AWS S3 Bucket</span></div>
        </div>
        <div class='footer'>Gesichert mit Velero Node-Agent (Kopia/Restic)</div>
    </div>
</body>
</html>
EOF"

velero backup create test-fsb-3 --include-namespaces test-app --wait