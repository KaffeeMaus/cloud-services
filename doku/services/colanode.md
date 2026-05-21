## ArgoCD & Kubernetes
Colanode wird durch ArgoCD in einem eigenem Namespace names "colanode" deployed. Die Konfiguration für die ArgoCD-Applikation ist unter "kubernetes/argocd-apps" zu finden.

| Einstellung | Status (Ja/Nein) |
| :--- | :---: |
| **Automatischer Sync** | Ja |
| **Selbstheilung (SelfHeal)** | Ja |
| **Ressourcen löschen (Prune)** | Ja |
| **Namespace automatisch erstellen** | Ja |
| **Manuelle Skalierung ignorieren** | Ja |
| **Helm Credentials senden** | Nein |
| **Externe Value-Files nutzen** | Ja |

Colanode bietet self-hosting von Haus aus an. Hierfür wird ein Helm-Chart bereitgestellt, welches unter "kubernetes/helm-charts" zu finden ist.

Achtung: Anpassungen dieser Chart werden nur über den sogenannten Helm-Values-Dateien realisiert.

## Helm Values
| Einstellung | Status (Ja/Nein) | Detail / Wert |
| :--- | :---: | :--- |
| **PostgreSQL aktiviert?** | **Ja** | Subchart ist aktiv. |
| **Redis aktiviert?** | **Ja** | Subchart ist aktiv. |
| **Externe Secrets für DBs?** | **Ja** | Nutzt `colanode-postgresql`. |
| **Automatische Account-Verifizierung?** | **Ja** | `ACCOUNT_VERIFICATION_TYPE: automatic`. |
| **Ressourcen-Limits gesetzt?** | **Ja** | Max. 800m CPU / 512Mi RAM. |
| **Service via LoadBalancer?** | **Nein** | Aktuell auf `NodePort` konfiguriert. |
| **Mehr als ein Replikat?** | **Ja** | Replicas werden mittels HPA der CPU-Last angepasst. Die Anzahl bewegt sich zwischen 1-10.|
| **Passwort-Referenzen sicher?** | **Ja** | Passwörter werden aus K8s-Secrets geladen. |

## Secrets
Für den vollständigen Stack werden 2 verschiedene Secrets benötigt. Zum einen "colanode-postgresql" und zum anderen "colanode-secrets".

Beide Dateien enthalten aktuell die gleichen Keys namens:
- postgres-password
- redis-password
- minio-password
- valkey-password

## Probleme

### Secret Management
Die Konfiguration der Secrets stellte die größte Hürde im Deployment-Prozess dar. Die offizielle Dokumentation der Applikation lässt wesentliche Details zur automatisierten Secret-Einbindung vermissen. Darüberhinaus waren Logeinträge teilweise sehr irreführend was die Identifikation des Problem erschwerte. Hieraus bildete sich folgender Konflikt:

1. Hardcodierte Abhängigkeiten vs. Helm-Konfiguration

Obwohl in der values.yaml explizit Secret-Referenzen (z. B. via secretKeyRef für POSTGRES_PASSWORD) definiert wurden, scheint die Applikation an bestimmten Stellen eine implizite Erwartungshaltung an die Namensgebung zu haben:

    Applikations-Logik: Sucht teilweise hart nach einem Secret namens colanode-secrets.

    Datenbank-Subcharts: Erwarten (standardmäßig oder durch die Subchart-Logik) das Secret colanode-postgresql.

2. Aktueller Workaround (Sicherheitsrisiko)

Um die Betriebsbereitschaft kurzfristig sicherzustellen, wurde ein redundanter Workaround implementiert:

    Die Passwörter wurden identisch in beiden Secrets (colanode-secrets und colanode-postgresql) hinterlegt.

    Dies führt zu einer „Single Point of Failure“-Problematik und widerspricht dem Prinzip der Separation of Concerns.

geschätzter Aufwand
Durch irreführende Fehlermeldungen und fehlende Dokumentation wurde konnte das Problem nicht direkt eingegrenzt werden und es wurde an falscher Stelle nach Lösungen gesucht.

3. Offene Evaluierung

Es muss untersucht werden, warum die in der values.yaml unter additionalEnv definierten valueFrom-Referenzen nicht konsistent von allen Komponenten des Stacks aufgelöst werden. Ziel ist es, die Applikation so zu konfigurieren, dass sie ausschließlich eine einzige, definierte „Single Source of Truth“ für Zugangsdaten nutzt.

### ArgoCD Deployment
Beim Deployment in verschiedene Namespaces war Anfangs nicht klar, dass Berechtigungseinstellungen fehlten. Dies hat ebenfalls zu Verzögerungne geführt.