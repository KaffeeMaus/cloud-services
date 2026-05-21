### Das Problem

ArgoCD konnte nicht syncen (Timeouts) und später das Repo nicht klonen.

### Die Ursachen
Nach viel debuggen und Fehlersuche zwischen ssh-keys, Verbindungsproblemen und gitlab-ci pipeline:
1. **Netzwerk (MTU):** OpenStack erlaubt max. **1442** Bytes. RKE2/Canal sendete standardmäßig **1450** (+50 Overhead) -> Pakete wurden verworfen.
2. **Konfigurations-Lücke:** Obwohl der Tunnel (`flannel.1`) via Cloud-Init korrigiert wurde (1392), blieben die Pods (`eth0`) stur auf 1450, weil das CNI-Plugin separate Einstellungen nutzt.
3. **Authentifizierung:** Der SSH-Key für GitLab war passwortgeschützt ("passphrase protected"), ArgoCD kann aber kein Passwort eingeben.

### Die erste Lösung

1. **Host-Fix:** Datei `50-network.yaml` in Cloud-Init erstellt -> Setzt Tunnel auf **1392**.
2. **Pod-Fix:** `HelmChartConfig` (Manifest) in Cloud-Init erstellt -> Zwingt CNI-Plugin via Helm-Values, auch für Pods **1392** zu nutzen.
* *Wichtig:* `metadata` (name/namespace) mussten ergänzt werden, damit RKE2 die Config anwendet.


3. **SSH-Fix:** Verwendung eines SSH-Keys **ohne Passwort** (Deploy Key) oder Entfernen der Passphrase.
4. **Reset:** Nodes via Terraform (`destroy`/`apply`) neu gebaut, damit alle Änderungen greifen.

Das hat nicht funktioniert, weil Kubernetes auf das Canal CNI Plugin für Netzwerke zurück greift. Hierdurch gibt es für die MTU kein Single Source of trouth mehr. Ein weiterer Versuch war die Konfiguration über cloud-init, jedoch wurde die MTU für den Worker oder den Controller übernommen, aber nicht für den Pod selbst.

Die Entgültige Lösung war ein nicht zufriendend stellender Fix im setup-script:
	kubectl get configmap rke2-canal-config -n kube-system -o yaml | \
		sed 's/"mtu":.*/"mtu": 1350,/' | \
		sed 's/veth_mtu: .*/veth_mtu: "1350"/' | \
		kubectl apply -f -
	kubectl rollout restart daemonset rke2-canal -n kube-system
	kubectl rollout status daemonset rke2-canal -n kube-system
