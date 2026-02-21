# 🚀 Kafka Stack Kubernetes — Documentation Complète

**Cluster**: `gnspd-kafka` | **Mode**: KRaft (sans Zookeeper) | **Réplicas**: 3 | **Stockage**: hostPath NFS

---

## 📋 Table des matières

1. [Architecture](#-architecture)
2. [Structure des fichiers](#-structure-des-fichiers)
3. [Prérequis](#-prérequis)
4. [Déploiement](#-déploiement)
5. [Vérification](#-vérification)
6. [Accès aux services](#-accès-aux-services)
7. [Connexion clients](#-connexion-clients-backend)
8. [Sécurité & Credentials](#-sécurité--credentials)
9. [Administration](#-administration-kafka-cli)
10. [Maintenance & Backup](#-maintenance--backup)
11. [Troubleshooting](#-troubleshooting)
12. [Ressources Kubernetes](#-ressources-kubernetes)

---

## 🏗️ Architecture

```
                    ┌─────────────────────────────────────────────────┐
                    │           Namespace: gnspd-kafka                │
                    │                                                   │
                    │  ┌──────────────────────────────────────────┐   │
                    │  │     Kafka StatefulSet (3 replicas HA)    │   │
                    │  │                                            │   │
                    │  │  kafka-0 ←→ PV: /mnt/data-service-public/kafka/data   │
                    │  │  kafka-1 ←→ PV: /mnt/data-service-public/kafka/data1  │
                    │  │  kafka-2 ←→ PV: /mnt/data-service-public/kafka/data2  │
                    │  │                                            │   │
                    │  │  Listeners:                               │   │
                    │  │   • SASL_PLAINTEXT :9092  (clients)       │   │
                    │  │   • INTERNAL       :29092 (inter-broker)  │   │
                    │  │   • CONTROLLER     :9093  (KRaft quorum)  │   │
                    │  └──────────────────────────────────────────┘   │
                    │                                                   │
                    │  ┌─────────────────┐  ┌──────────────────┐     │
                    │  │ Schema Registry │  │    Kafka UI      │     │
                    │  │ Port 8081       │  │    Port 8080     │     │
                    │  │ 1 replica       │  │    1 replica     │     │
                    │  └─────────────────┘  └──────────────────┘     │
                    │                                                   │
                    │  ┌──────────────────────────────────────────┐   │
                    │  │  Kafka CLI — Outils d'administration      │   │
                    │  └──────────────────────────────────────────┘   │
                    │                                                   │
                    │  Node Affinity: sp-node-worker01..07             │
                    └─────────────────────────────────────────────────┘

Security: SASL/PLAIN | Storage: hostPath ReadWriteOnce (50Gi/pod)
```

### Avantages vs Docker-Compose

| Aspect | Docker-Compose | Kubernetes |
|--------|---------------|------------|
| Réplicas | 1 instance | **3 instances HA** |
| Auto-healing | ❌ | ✅ Redémarrage auto |
| Scaling | Manuel | `kubectl scale` |
| Sécurité | Fichier local | **K8s Secrets + RBAC** |
| Load Balancing | ❌ | ✅ ClusterIP + NodePort |

---

## 📂 Structure des fichiers

```
kafka/
├── 00-namespace.yaml                  # Namespace gnspd-kafka
├── 01-secrets.yaml                    # Credentials (kafka-credentials + kafka-ui-login)
├── 01-secrets-updated.yaml            # JAAS secrets (kafka-jaas-secret)
├── 02-configmap.yaml                  # ConfigMaps (kafka, schema-registry, kafka-ui)
├── 03-storage.yaml                    # PersistentVolumes + PersistentVolumeClaims
├── 04-kafka-statefulset.yaml          # ⭐ StatefulSet Kafka (3 replicas) + Services
├── 05-kafka-jaas-configmap.yaml       # JAAS serveur (kafka_server_jaas.conf)
├── 06-rbac.yaml                       # ServiceAccounts + Roles + RoleBindings
├── 07-schema-registry.yaml            # Deployment Schema Registry
├── 08-kafka-ui.yaml                   # Deployment Kafka UI dashboard
├── 09-kafka-cli.yaml                  # Deployment Kafka CLI (tools)
├── 10-kafka-client-jaas.yaml          # JAAS client config
├── 11-ingress.yaml                    # Ingress (optionnel)
├── kustomization.yaml                 # Orchestration Kustomize
├── deploy.sh                          # ⭐ Script déploiement automatisé
└── README.md                          # Ce fichier
```

### Ordre de déploiement

| # | Fichier | Rôle |
|---|---------|------|
| 1 | `00-namespace.yaml` | Namespace |
| 2 | `01-secrets.yaml` + `01-secrets-updated.yaml` | Credentials |
| 3 | `02-configmap.yaml` + `05-kafka-jaas-configmap.yaml` + `10-kafka-client-jaas.yaml` | Configuration |
| 4 | `03-storage.yaml` | Stockage |
| 5 | `06-rbac.yaml` | RBAC |
| 6 | `04-kafka-statefulset.yaml` | **Kafka** ⏳ attendre Ready |
| 7 | `07-schema-registry.yaml` + `08-kafka-ui.yaml` + `09-kafka-cli.yaml` | Services |
| 8 | `11-ingress.yaml` | Exposition externe (optionnel) |

---

## 📦 Prérequis

### Cluster Kubernetes
- Version **v1.20+**, kubectl configuré
- Nœuds workers : `sp-node-worker01` à `sp-node-worker07`


### Stockage hostPath — Configuration des droits et utilisateurs

> **Contexte** : L'image Confluent Kafka (`cp-kafka:7.5.0`) s'exécute avec l'UID **1000** (user `appuser`, groupe `appuser` GID **1000**). Les répertoires hostPath doivent appartenir à cet utilisateur.

#### 1. Créer l'utilisateur `kafka` sur chaque nœud worker

À exécuter sur **chaque nœud** (`sp-node-worker01` à `sp-node-worker07`) :

```bash
# Créer le groupe kafka avec GID 1000
sudo groupadd -g 1000 kafka

# Créer l'utilisateur kafka avec UID 1000 (sans login shell)
sudo useradd -u 1000 -g 1000 -M -s /sbin/nologin kafka

# Vérifier
id kafka
# uid=1000(kafka) gid=1000(kafka) groupes=1000(kafka)
```

#### 2. Créer les répertoires de données

```bash
# Créer tous les répertoires
sudo mkdir -p /mnt/data-service-public/kafka/data
sudo mkdir -p /mnt/data-service-public/kafka/data1
sudo mkdir -p /mnt/data-service-public/kafka/data2
sudo mkdir -p /mnt/data-service-public/kafka/data-sr
```

#### 3. Appliquer les droits corrects (mode sécurisé)

```bash
# Propriétaire = kafka (UID 1000 / GID 1000)
sudo chown -R 1000:1000 /mnt/data-service-public/kafka

# Droits : propriétaire rwx, groupe rx, autres aucun droit
sudo chmod -R 750 /mnt/data-service-public/kafka

# Vérifier
ls -la /mnt/data-service-public/kafka/
# drwxr-x--- 2 kafka kafka  ... data
# drwxr-x--- 2 kafka kafka  ... data1
# drwxr-x--- 2 kafka kafka  ... data2
# drwxr-x--- 2 kafka kafka  ... data-sr
```

> Si vous préférez un mode plus permissif (déploiement rapide/dev) :
> ```bash
> sudo chmod -R 777 /mnt/data-service-public/kafka
> ```

#### 4. Table des répertoires et PVs associés

| PV | Chemin | Pod | UID requis |
|----|--------|-----|-----------|
| `kafka-pv-0` | `/mnt/data-service-public/kafka/data` | kafka-0 | 1000 |
| `kafka-pv-1` | `/mnt/data-service-public/kafka/data1` | kafka-1 | 1000 |
| `kafka-pv-2` | `/mnt/data-service-public/kafka/data2` | kafka-2 | 1000 |
| `schema-registry-pv` | `/mnt/data-service-public/kafka/data-sr` | schema-registry | 1000 |

#### 5. Configuration NFS (si stockage partagé NFS/SAN)

Si `/mnt/data-service-public` est un **montage NFS** partagé entre tous les workers, configurer sur le **serveur NFS** :

```bash
# Sur le serveur NFS — /etc/exports
/mnt/data-service-public  sp-node-worker01(rw,sync,no_subtree_check,no_root_squash)
/mnt/data-service-public  sp-node-worker02(rw,sync,no_subtree_check,no_root_squash)
/mnt/data-service-public  sp-node-worker03(rw,sync,no_subtree_check,no_root_squash)
/mnt/data-service-public  sp-node-worker04(rw,sync,no_subtree_check,no_root_squash)
/mnt/data-service-public  sp-node-worker05(rw,sync,no_subtree_check,no_root_squash)
/mnt/data-service-public  sp-node-worker06(rw,sync,no_subtree_check,no_root_squash)
/mnt/data-service-public  sp-node-worker07(rw,sync,no_subtree_check,no_root_squash)

# Appliquer
sudo exportfs -ra
sudo systemctl restart nfs-server
```

Sur **chaque nœud worker** — vérifier le montage :

```bash
# Vérifier que NFS est monté
df -h | grep data-service-public
mount | grep data-service-public

# Si pas monté, monter manuellement
sudo mount -t nfs <NFS_SERVER_IP>:/mnt/data-service-public /mnt/data-service-public

# Pour le montage permanent — /etc/fstab
<NFS_SERVER_IP>:/mnt/data-service-public  /mnt/data-service-public  nfs  defaults,_netdev  0  0
```

#### 6. Vérification finale sur chaque nœud

```bash
# Script de vérification rapide
for dir in data data1 data2 data-sr; do
  path="/mnt/data-service-public/kafka/$dir"
  echo -n "$path : "
  stat -c "owner=%U(%u) group=%G(%g) perm=%a" $path
done

# Résultat attendu :
# /mnt/data-service-public/kafka/data   : owner=kafka(1000) group=kafka(1000) perm=750
# /mnt/data-service-public/kafka/data1  : owner=kafka(1000) group=kafka(1000) perm=750
# /mnt/data-service-public/kafka/data2  : owner=kafka(1000) group=kafka(1000) perm=750
# /mnt/data-service-public/kafka/data-sr: owner=kafka(1000) group=kafka(1000) perm=750
```


---

## 🚀 Déploiement

### Option 1 — Script automatisé (recommandé)

```bash
chmod +x deploy.sh
./deploy.sh deploy    # Déployer la stack
./deploy.sh verify    # Vérifier l'état
./deploy.sh access    # Afficher les infos d'accès
./deploy.sh cleanup   # Supprimer toutes les ressources
```

### Option 2 — Manuel étape par étape

```bash
# Phase 1: Fondation
kubectl apply -f 00-namespace.yaml
kubectl apply -f 01-secrets.yaml 01-secrets-updated.yaml

# Phase 2: Configuration
kubectl apply -f 02-configmap.yaml 05-kafka-jaas-configmap.yaml 10-kafka-client-jaas.yaml

# Phase 3: Stockage + RBAC
kubectl apply -f 03-storage.yaml
kubectl apply -f 06-rbac.yaml

# Phase 4: Kafka (attendre qu'il soit prêt)
kubectl apply -f 04-kafka-statefulset.yaml
kubectl wait --for=condition=Ready pod -l app=kafka -n gnspd-kafka --timeout=300s

# Phase 5: Services
kubectl apply -f 07-schema-registry.yaml 08-kafka-ui.yaml 09-kafka-cli.yaml

# Phase 6: Ingress (optionnel)
kubectl apply -f 11-ingress.yaml
```

### Option 3 — Kustomize

```bash
kubectl apply -k .
```

---

## ✅ Vérification

```bash
# Tous les pods (doivent être Running/Ready)
kubectl get pods -n gnspd-kafka

# Services
kubectl get svc -n gnspd-kafka

# Volumes persistants
kubectl get pv,pvc -n gnspd-kafka

# Logs Kafka en temps réel
kubectl logs -n gnspd-kafka kafka-0 -f

# Describe d'un pod en erreur
kubectl describe pod kafka-0 -n gnspd-kafka
```

**Résultat attendu** :

```
NAME                              READY   STATUS    RESTARTS
kafka-0                           1/1     Running   0
kafka-1                           1/1     Running   0
kafka-2                           1/1     Running   0
schema-registry-xxxxx             1/1     Running   0
kafka-ui-xxxxx                    1/1     Running   0
kafka-cli-xxxxx                   1/1     Running   0
```

---

## 🌐 Accès aux services

### Ports disponibles

| Service | Interne (ClusterIP) | NodePort | Usage |
|---------|---------------------|----------|-------|
| Kafka Broker | `kafka:9092` | `30092` | Clients SASL_PLAINTEXT |
| Kafka Internal | `kafka:29092` | — | Inter-broker |
| Kafka Controller | `kafka:9093` | `30093` | KRaft quorum |
| Schema Registry | `schema-registry:8081` | `30281` | API REST |
| Kafka UI | `kafka-ui:8080` | `30280` | Dashboard web |

### Kafka UI (Dashboard Web)

```bash
# NodePort (production on-premise)
http://<NODE_IP>:30280

# Port-forward (développement)
kubectl port-forward -n gnspd-kafka svc/kafka-ui 8080:8080
# → http://localhost:8080
```

**Credentials UI** :
```
Username : admin
Password : @Gn5pD!Adm#2026$Kf4zXrQmL9wN!vPbTy
```

### Schema Registry

```bash
# NodePort
curl http://<NODE_IP>:30281/subjects

# Port-forward
kubectl port-forward -n gnspd-kafka svc/schema-registry 8081:8081
curl http://localhost:8081/subjects
```

### Tous les port-forwards d'un coup

```bash
kubectl port-forward -n gnspd-kafka svc/kafka-ui 8080:8080 &
kubectl port-forward -n gnspd-kafka svc/schema-registry 8081:8081 &
kubectl port-forward -n gnspd-kafka svc/kafka 29092:29092 &

# Arrêter
pkill -f "kubectl port-forward"
```

---

## 📡 Connexion clients backend

### Depuis l'intérieur du cluster K8s

| Paramètre | Valeur |
|-----------|--------|
| `BOOTSTRAP_SERVERS` | `kafka.gnspd-kafka.svc.cluster.local:29092` (PLAINTEXT) |
| `BOOTSTRAP_SERVERS` (SASL) | `kafka.gnspd-kafka.svc.cluster.local:9092` |
| `SECURITY_PROTOCOL` | `SASL_PLAINTEXT` |
| `SASL_MECHANISM` | `PLAIN` |
| `USERNAME` | `kafka-admin` |
| `PASSWORD` | `K@fk4#Adm!n$Gn5pD@2026!zX7qR#mPvL9wN` |

### Python (aiokafka)

```python
from aiokafka import AIOKafkaProducer

producer = AIOKafkaProducer(
    bootstrap_servers=['<NODE_IP>:30092'],
    security_protocol="SASL_PLAINTEXT",
    sasl_mechanism="PLAIN",
    sasl_plain_username="kafka-admin",
    sasl_plain_password="K@fk4#Adm!n$Gn5pD@2026!zX7qR#mPvL9wN"
)
```

### Java / Spring Boot

```properties
spring.kafka.bootstrap-servers=<NODE_IP>:30092
spring.kafka.security.protocol=SASL_PLAINTEXT
spring.kafka.properties.sasl.mechanism=PLAIN
spring.kafka.properties.sasl.jaas.config=org.apache.kafka.common.security.plain.PlainLoginModule required username="kafka-admin" password="K@fk4#Adm!n$Gn5pD@2026!zX7qR#mPvL9wN";
```

### Node.js (kafkajs)

```javascript
const { Kafka } = require('kafkajs');
const kafka = new Kafka({
  clientId: 'my-app',
  brokers: ['<NODE_IP>:30092'],
  ssl: false,
  sasl: {
    mechanism: 'plain',
    username: 'kafka-admin',
    password: 'K@fk4#Adm!n$Gn5pD@2026!zX7qR#mPvL9wN',
  },
});
```

### Go (sarama)

```go
config := sarama.NewConfig()
config.Net.SASL.Enable = true
config.Net.SASL.Mechanism = sarama.PlainTypeName
config.Net.SASL.User = "kafka-admin"
config.Net.SASL.Password = "K@fk4#Adm!n$Gn5pD@2026!zX7qR#mPvL9wN"
producer, _ := sarama.NewSyncProducer([]string{"<NODE_IP>:30092"}, config)
```

---

## 🔐 Sécurité & Credentials

### Utilisateurs SASL/PLAIN

| Utilisateur | Mot de passe | Rôle |
|-------------|-------------|------|
| `kafka-admin` | `K@fk4#Adm!n$Gn5pD@2026!zX7qR#mPvL9wN` | Administrateur cluster |
| `kafka-ui` | `Kf$Ui!8Gn5pD@2026#xZmQrL7vWn!Tp3Yd` | Interface web |
| `schema-registry` | `Sc#Reg!Gn5pD@2026$kXzRm9Lw#vPqT7Nb` | Registre de schéma |
| `admin` (UI dashboard) | `@Gn5pD!Adm#2026$Kf4zXrQmL9wN!vPbTy` | Login Kafka UI |

### Secrets Kubernetes

| Secret | Contenu |
|--------|---------|
| `kafka-credentials` | Credentials kafka-admin, kafka-ui, schema-registry |
| `kafka-ui-login` | Login dashboard web (admin) |
| `kafka-jaas-secret` | Config JAAS SASL_PLAINTEXT + INTERNAL |

### Renouveler les credentials

```bash
# Supprimer les anciens secrets
kubectl delete secret kafka-jaas-secret kafka-credentials kafka-ui-login -n gnspd-kafka

# Appliquer les nouveaux
kubectl apply -f 01-secrets.yaml
kubectl apply -f 01-secrets-updated.yaml

# Redémarrer tous les composants
kubectl rollout restart statefulset/kafka -n gnspd-kafka
kubectl rollout restart deployment/schema-registry deployment/kafka-ui -n gnspd-kafka
```

### RBAC

```
ServiceAccount: kafka, schema-registry, kafka-ui, kafka-cli
Permissions   : pods/get/list/watch, services/get/list, configmaps/get, secrets/get
```

---

## 🛠️ Administration Kafka CLI

```bash
# Entrer dans le container CLI
kubectl exec -it -n gnspd-kafka deployment/kafka-cli -- bash

# Lister les topics
kafka-topics --list --bootstrap-server kafka:29092

# Créer un topic
kafka-topics --create \
  --topic mon-topic \
  --partitions 3 \
  --replication-factor 3 \
  --bootstrap-server kafka:29092

# Décrire les topics
kafka-topics --describe --bootstrap-server kafka:29092

# Vérifier le quorum KRaft
kafka-metadata-quorum describe --bootstrap-server kafka:9093

# Vérifier les brokers
kafka-broker-api-versions --bootstrap-server kafka:29092

# Produire un message test
kafka-console-producer --topic mon-topic --bootstrap-server kafka:29092

# Consommer des messages
kafka-console-consumer --topic mon-topic --from-beginning --bootstrap-server kafka:29092
```

---

## 📊 Maintenance & Backup

### Scaling Kafka

```bash
# Augmenter le nombre de brokers
kubectl scale statefulset kafka -n gnspd-kafka --replicas=5

# Suivre le déploiement
kubectl get statefulset kafka -n gnspd-kafka -w
```

### Rolling Restart

```bash
kubectl rollout restart statefulset/kafka -n gnspd-kafka
kubectl rollout status statefulset/kafka -n gnspd-kafka
```

### Backup des données

```bash
# Via SSH sur le nœud (recommandé)
ssh user@<NODE_IP> "tar -czf /backup/kafka-$(date +%Y%m%d).tar.gz \
  /mnt/data-service-public/kafka"

# Via kubectl cp
kubectl cp gnspd-kafka/kafka-0:/var/lib/kafka/data ./backup/kafka-0/
kubectl cp gnspd-kafka/kafka-1:/var/lib/kafka/data ./backup/kafka-1/
kubectl cp gnspd-kafka/kafka-2:/var/lib/kafka/data ./backup/kafka-2/
```

### Monitorage

```bash
# Consommation mémoire/CPU
kubectl top pods -n gnspd-kafka

# Espace disque sur les nœuds
kubectl exec -n gnspd-kafka kafka-0 -- df -h /var/lib/kafka/data

# Événements du namespace
kubectl get events -n gnspd-kafka --sort-by='.lastTimestamp'
```

---

## 🔍 Troubleshooting

### Kafka pods en CrashLoopBackOff

```bash
# Voir les logs
kubectl logs -n gnspd-kafka kafka-0 --previous

# Vérifier les events
kubectl describe pod kafka-0 -n gnspd-kafka

# Checklist:
# 1. hostPath accessible sur le nœud ?
ssh user@<NODE_IP> "ls -la /mnt/data-service-public/kafka/"

# 2. Secrets correctement créés ?
kubectl get secrets -n gnspd-kafka
kubectl describe secret kafka-jaas-secret -n gnspd-kafka

# 3. ConfigMap JAAS correct ?
kubectl get configmap kafka-jaas-config -n gnspd-kafka -o yaml
```

### Erreurs SASL/Authentication failed

```bash
# Vérifier les credentials dans les secrets
kubectl get secret kafka-credentials -n gnspd-kafka -o yaml

# Recréer les secrets et redémarrer
kubectl delete secret kafka-credentials kafka-jaas-secret -n gnspd-kafka
kubectl apply -f 01-secrets.yaml 01-secrets-updated.yaml
kubectl rollout restart statefulset/kafka -n gnspd-kafka
```

### Schema Registry ne démarre pas

```bash
kubectl logs -n gnspd-kafka deployment/schema-registry

# Vérifier la connexion Kafka (doit être Ready avant de déployer SR)
kubectl get pods -n gnspd-kafka -l app=kafka
```

### PVC en Pending

```bash
kubectl describe pvc -n gnspd-kafka

# Vérifier que les PV existent
kubectl get pv | grep kafka

# Vérifier les permissions du hostPath sur le nœud
ssh user@<NODE_IP> "ls -la /mnt/data-service-public/kafka/"
```

### Pas d'espace disque

```bash
kubectl exec -n gnspd-kafka kafka-0 -- df -h
# Augmenter le stockage ou nettoyer les vieux logs
```

---

## 📊 Ressources Kubernetes

### Pods et ressources

| Service | Type | Réplicas | RAM | CPU |
|---------|------|----------|-----|-----|
| Kafka | StatefulSet | 3 | 512Mi — 1Gi | 250m — 500m |
| Schema Registry | Deployment | 1 | 256Mi — 512Mi | 100m — 500m |
| Kafka UI | Deployment | 1 | 256Mi — 512Mi | 100m — 500m |
| Kafka CLI | Deployment | 1 | 128Mi — 256Mi | 100m — 250m |

### Stockage

| PV | Taille | Mode | Chemin |
|----|--------|------|--------|
| `kafka-pv-0` | 50Gi | ReadWriteOnce | `/mnt/data-service-public/kafka/data` |
| `kafka-pv-1` | 50Gi | ReadWriteOnce | `/mnt/data-service-public/kafka/data1` |
| `kafka-pv-2` | 50Gi | ReadWriteOnce | `/mnt/data-service-public/kafka/data2` |
| `schema-registry-pv` | 10Gi | ReadWriteOnce | `/mnt/data-service-public/kafka/data-sr` |

### Services réseau

| Service | Type | Ports |
|---------|------|-------|
| `kafka-headless` | ClusterIP (None) | 9092, 29092, 9093 |
| `kafka` | ClusterIP | 9092, 29092, 9093 |
| `schema-registry` | ClusterIP | 8081 |
| `kafka-ui` | ClusterIP | 8080 |
| NodePorts external | NodePort | 30092, 30093, 30280, 30281 |

### Node Affinity

Les pods Kafka sont contraints aux nœuds :
`sp-node-worker01` · `sp-node-worker02` · `sp-node-worker03` · `sp-node-worker04` · `sp-node-worker05` · `sp-node-worker06` · `sp-node-worker07`

---

## ✅ Checklist de déploiement

- [ ] Créer les répertoires hostPath sur chaque nœud worker
- [ ] Vérifier l'accès kubectl au cluster
- [ ] Appliquer les manifestes dans l'ordre (ou `./deploy.sh deploy`)
- [ ] Attendre que les 3 pods Kafka soient `Running`
- [ ] Vérifier Schema Registry et Kafka UI
- [ ] Tester la connexion via port-forward
- [ ] Configurer les clients applicatifs avec les bons credentials

---

## 📝 Versions

| Composant | Version |
|-----------|---------|
| Kafka (Confluent) | 7.5.0 |
| Schema Registry | 7.5.0 |
| Kafka UI | v0.7.2 |
| Kubernetes | 1.20+ |

---

*Namespace: `gnspd-kafka` — Cluster Mode: KRaft (sans Zookeeper) — Février 2026*
