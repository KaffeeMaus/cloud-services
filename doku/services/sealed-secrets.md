## Sealed Secrets?
**Das Problem:**
Standard-Kubernetes-Secrets (`kind: Secret`) sind lediglich base64-kodiert, nicht verschlüsselt. Das Speichern dieser Dateien in einem öffentlichen oder sogar privaten Git-Repository stellt ein erhebliches Sicherheitsrisiko dar ("Secret Sprawl").

**Die Lösung:**
Wir benötigen einen Weg, Secrets sicher in Git zu versionieren, um GitOps-Workflows zu ermöglichen. Hier kommt **Sealed Secrets** zum Einsatz. Es besteht aus zwei Komponenten:

1. **Cluster-Komponente (Controller):** Ein Service, der im Kubernetes-Cluster läuft. Er besitzt einen privaten Schlüssel (Private Key).
2. **Client-Komponente (kubeseal):** Ein CLI-Tool für den Entwickler. Es nutzt den öffentlichen Schlüssel (Public Key) des Clusters.

**Funktionsweise (Asymmetrische Verschlüsselung):**
Das Client-Programm verschlüsselt das Secret lokal mit dem *Public Key*. Diese verschlüsselte Datei (`SealedSecret`) kann sicher in Git gespeichert werden, da sie nur mit dem *Private Key* entschlüsselt werden kann, der das Cluster niemals verlässt.

---

## 2. Erstellung des Basis-Secrets

Zunächst wird ein klassisches Kubernetes Secret lokal als YAML-Datei erstellt.
*Hinweis: Diese Datei darf **niemals** in Git eingecheckt werden.*

**Beispiel (`colanode_secret.yaml`):**

```yaml
apiVersion: v1
kind: Secret
metadata:
  name: colanode-postgresql
  namespace: colanode
type: Opaque
stringData:
  postgres-password: "MeinSuperSicheresPasswort123!"

```

---

## 3. Der Verschlüsselungsprozess (Sealing)

Mit dem Befehl `kubeseal` wird aus dem unsicheren Secret ein sicheres `SealedSecret`.
Der Befehl liest das Secret, verschlüsselt es und speichert das Ergebnis direkt in der Zielstruktur für Git.

```bash
kubeseal --controller-name sealed-secrets < colanode_secret.yaml > ./../kubernetes/secrets/colanode-secret-sealed.yaml

```

* `--controller-name sealed-secrets`: Gibt an, wie der Service des Controllers im Cluster heißt, um den Public Key abzufragen.
* `<`: Input Redirection (Quelle).
* `>`: Output Redirection (Ziel).

Jetzt kann dieses Secret in das Git-Repository gepushed werden.

---

## 4. Deployment der Secrets

Nachdem die `SealedSecret`-Dateien erstellt wurden, müssen sie in das Cluster gebracht werden, damit der Controller sie in echte Secrets umwandeln kann.

### 4.1 Manueller Weg (Testing)

Um die Funktionalität zu testen, können die verschlüsselten Dateien manuell angewendet werden.

```bash
cd secrets-sealed/
kubectl apply -f colanode-secret-sealed1.yaml 
kubectl apply -f colanode-secret-sealed2.yaml

```
1. Das `SealedSecret`-Objekt wird im Cluster erstellt -> Der Sealed-Secrets-Controller (im `kube-system` oder `sealed-secrets` Namespace) bemerkt das neue Objekt.
3. Der Controller versucht, den Inhalt mit seinem Private Key zu entschlüsseln.
4. Bei Erfolg erstellt der Controller automatisch das originale `Kind: Secret` im Ziel-Namespace (z.B. `colanode`).
5. Die Anwendung (Deployment/Pod) kann das Secret nun wie gewohnt nutzen.

### 4.2 Der GitOps Weg (ArgoCD Automatisierung)

Im produktiven Betrieb wird das manuelle `kubectl apply` durch **ArgoCD** ersetzt. Dies garantiert, dass der Zustand im Cluster immer dem im Git entspricht.

**Workflow:**

1. **Commit:** Die durch `kubeseal` erzeugten Dateien (z.B. in `kubernetes/secrets`) werden in das Git-Repository gepusht.
2. **ArgoCD Sync:** ArgoCD überwacht das Repository. Es erkennt die neuen Dateien im Ordner `kubernetes/secrets`.
3. **Deployment:** ArgoCD wendet die `SealedSecret`-Ressourcen im Cluster an.
4. **Entschlüsselung:** Der Sealed-Secrets-Controller übernimmt (wie im manuellen Schritt) die Arbeit:
* Er sieht das von ArgoCD verwaltete SealedSecret.
* Er entschlüsselt es.
* Er erstellt das "echte" Secret im Ziel-Namespace.

**Vorteil:** Die sensiblen Daten liegen verschlüsselt öffentlich im Git ("Source of Truth"), während die entschlüsselten, nutzbaren Daten nur flüchtig im Arbeitsspeicher/Etcd des Clusters existieren.