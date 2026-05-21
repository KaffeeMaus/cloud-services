# Dokumentation HPA
Der Horizontal Pod Autoscaler (HPA) ist ein Kubernetes-Mechanismus zur automatischen Skalierung von Pods basierend auf Metriken wie CPU- oder Speicherauslastung und sorgt so für hohe Verfügbarkeit und effiziente Ressourcennutzung.

## Aufsetzen

Für die automatische Skalierung der Colanode-Anwendung wurde ein Horizontal Pod Autoscaler (HPA) implementiert. Dafür muss zunächst im Cluster der Metrics-Server installiert sein, der die notwendigen CPU- und Memory-Metriken bereitstellt.

    kubectl apply -f https://github.com/kubernetes-sigs/metrics-server/releases/latest/download/components.yaml


Anschließend wurde ein HPA-Manifest erstellt, dass das Colanode-Deployment bei festgelegten durchschnittlichen CPU-Auslastung automatisch zwischen minimal 1 und maximal 10 Replicas skaliert.


## Testing
Die Funktionsfähigkeit kann durch ein k6-Skript überprüft werden. Das k6-Skript `k6_load_test.js` simuliert eine steigende hohe Last und triggert dadurch das Hochskalieren. Das Skript startet man über die CLI mit `k6 run --env BASE_URL=$URL k6_load_test.js` unter der Vorraussetzung, dass k6 lokal installiert ist. Über das Grafana Dashboard `Colanode - HPA & CPU Scaling` kann man beobachten, wie der HPA bei steigender CPU-Last automatisch neue Pods erstellt und bei sinkender Last wieder herunterfährt. Ebenfalls kann mit `kubectl get hpa -n colanode -w` die CPU-Auslastung der Pods in Echtzeit beobachtet werden und mit `kubectl get pods -n colanode -w` kann die automatische Pod-Erstellung verfolgt werden.

## Problematiken
Das zentrale Problem war, dass der verwendete Cinder-Default-Storage im ReadWriteOnce-Modus (RWO) läuft, was bedeutet, dass ein Volume nur von einem Pod gleichzeitig gemountet werden kann. Horizontales Scaling erfordert jedoch ReadWriteMany (RWX), damit mehrere Pods gleichzeitig auf dasselbe Volume zugreifen können. Die Lösung bestand in der Migration auf CloudServ11SharedVolume, einen Shared-Storage der RWX unterstützt. Dazu wurde die Colanode-Konfiguration um Storage-Parameter erweitert und eine entsprechende StorageClass in der `storageclass.yaml` angelegt.
