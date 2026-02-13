# 🚀 Kafka Stack Kubernetes - Manifestes Complets

Ce répertoire contient tous les manifestes Kubernetes nécessaires pour déployer une **stack Kafka hautement disponible (HA) avec 3 replicas** utilisant un serveur NFS pour la persistance des données.

---

## 📦 Contenu du répertoire

### 🎯 Fichiers de déploiement (manifestes Kubernetes)

#### Ordre de déploiement recommandé:

| # | Fichier | Composant | Description |
|---|---------|-----------|-------------|
| 1 | `00-namespace.yaml` | Namespace | Crée le namespace `gnspd-kafka` |
| 2 | `01-secrets.yaml` | Secrets | Credentials utilisateurs (admin, UI, SR) |
| 2 | `01-secrets-updated.yaml` | Secrets | Configurations JAAS additionnelles |
| 3 | `02-configmap.yaml` | ConfigMaps | Variables d'environnement Kafka |
| 3 | `05-kafka-jaas-configmap.yaml` | ConfigMap | Configuration JAAS serveur |
| 3 | `10-kafka-client-jaas.yaml` | ConfigMap | Configuration JAAS client |
| 4 | `03-storage.yaml` | Storage | PersistentVolume (NFS) et PersistentVolumeClaims |
| 5 | `06-rbac.yaml` | RBAC | ServiceAccounts et Roles |
| 6 | `04-kafka-statefulset.yaml` | Kafka | StatefulSet 3 replicas (broker + controller KRaft) |
| 7 | `07-schema-registry.yaml` | Schema Registry | Deployment Schema Registry |
| 8 | `08-kafka-ui.yaml` | Kafka UI | Deployment Kafka UI (web dashboard) |
| 9 | `09-kafka-cli.yaml` | CLI Tools | Deployment pour outils administratifs |
| 10 | `11-ingress.yaml` | Ingress | Accès externe (optionnel) |

### 📚 Documentation

- **`DEPLOYMENT_GUIDE.md`** - Guide complet de déploiement avec:
  - Architecture détaillée
  - Prérequis et configuration NFS
  - Ordre de déploiement
  - Vérification et troubleshooting
  - Monitoring et maintenance
  - Sécurité et best practices

- **`kustomization.yaml`** - Fichier Kustomize pour déploiement unifié

- **`deploy.sh`** - Script bash automatisé pour:
  - Vérifier les prérequis
  - Déployer la stack complète
  - Vérifier l'état du déploiement
  - Afficher les informations d'accès
  - Nettoyer les ressources

---

## 🏗️ Architecture

```
                     Kubernetes Namespace: gnspd-kafka
         ┌─────────────────────────────────────────────┐
         │                                               │
         │  Kafka StatefulSet (3 replicas - HA)         │
         │  ├─ kafka-0 (Pod 1)                          │
         │  ├─ kafka-1 (Pod 2)                          │
         │  └─ kafka-2 (Pod 3)                          │
         │      │                                        │
         │      └─→ NFS PV (192.168.11.77)             │
         │          ├─ /kafka-0                         │
         │          ├─ /kafka-1                         │
         │          └─ /kafka-2                         │
         │                                               │
         │  Supporting Services                         │
         │  ├─ Schema Registry (1 replica)              │
         │  ├─ Kafka UI (1 replica) - Web Dashboard    │
         │  └─ Kafka CLI (1 replica) - Admin Tools     │
         │                                               │
         └─────────────────────────────────────────────┘

Sécurité: SASL/PLAIN (3 utilisateurs: kafka-admin, kafka-ui, schema-registry)
Persistence: NFS ReadWriteMany avec subPaths pour isolation
```

---

## 🚀 Quick Start

### Option 1: Script automatisé (RECOMMANDÉ)

```bash
# Rendre le script exécutable
chmod +x deploy.sh

# Déployer la stack
./deploy.sh deploy

# Vérifier le statut
./deploy.sh verify

# Voir les infos d'accès
./deploy.sh access

# Nettoyer (si besoin)
./deploy.sh cleanup
```

### Option 2: Déploiement manuel

```bash
# Appliquer tous les manifestes dans l'ordre
kubectl apply -f 00-namespace.yaml
kubectl apply -f 01-secrets.yaml 01-secrets-updated.yaml
kubectl apply -f 02-configmap.yaml 05-kafka-jaas-configmap.yaml 10-kafka-client-jaas.yaml
kubectl apply -f 03-storage.yaml
kubectl apply -f 06-rbac.yaml
kubectl apply -f 04-kafka-statefulset.yaml

# Attendre que Kafka soit prêt
kubectl wait --for=condition=Ready pod -l app=kafka -n gnspd-kafka --timeout=300s

# Déployer les services additionnels
kubectl apply -f 07-schema-registry.yaml 08-kafka-ui.yaml 09-kafka-cli.yaml
```

### Option 3: Kustomize

```bash
# Déployer avec Kustomize
kubectl apply -k .

# Vérifier
kubectl get all -n gnspd-kafka
```

---

## 📋 Prérequis

### Cluster Kubernetes
- ✅ Version 1.20+
- ✅ Accès kubectl configuré
- ✅ Ressources suffisantes (minimum 3 nœuds recommandés)

### Serveur NFS
- ✅ IP: `192.168.11.77`
- ✅ Export: `/usr/share/k8s/kafka/data`
- ✅ Espace disque: 100Gi (recommandé)
- ✅ Permissions: 777 ou UID 1000

**Configuration NFS**:
```bash
# Sur le serveur NFS
sudo mkdir -p /usr/share/k8s/kafka/data
sudo chmod 777 /usr/share/k8s/kafka/data
echo "/usr/share/k8s/kafka/data *(rw,sync,no_subtree_check,no_root_squash)" | sudo tee -a /etc/exports
sudo exportfs -ra
```

---

## ⚙️ Configuration personnalisée

### Changer l'IP NFS
Modifier dans `03-storage.yaml`:
```yaml
nfs:
  server: "YOUR_NFS_IP"                    # Remplacer
  path: "/your/nfs/path"                   # Remplacer
```

### Changer le nombre de replicas Kafka
Modifier dans `04-kafka-statefulset.yaml`:
```yaml
spec:
  replicas: 3  # Changer le nombre
```

### Augmenter les ressources
Modifier les sections `resources` dans les manifestes:
```yaml
resources:
  requests:
    memory: "512Mi"   # Augmenter si besoin
    cpu: "250m"
  limits:
    memory: "1Gi"
    cpu: "500m"
```

### Générer des credentials sécurisés
```bash
# Générer mots de passe
openssl rand -base64 32  # Répéter 3 fois pour 3 utilisateurs

# Éditer les Secrets
kubectl edit secret kafka-credentials -n gnspd-kafka
```

---

## ✅ Vérification du déploiement

### 1. Vérifier les pods
```bash
kubectl get pods -n gnspd-kafka
# Tous les pods doivent être en "Running" et "Ready"
```

### 2. Accéder à Kafka UI
```bash
kubectl port-forward -n gnspd-kafka svc/kafka-ui 8080:8080
# Ouvrir: http://localhost:8080
# Login: admin / U6VbJ97S0PwLv0ftAGcisODSC98mQRt3
```

### 3. Accéder à Kafka CLI
```bash
kubectl exec -it -n gnspd-kafka deployment/kafka-cli -- bash

# À l'intérieur du container:
kafka-topics --list --bootstrap-server kafka:29092
kafka-metadata-quorum describe --bootstrap-server kafka:9093
```

### 4. Vérifier le stockage NFS
```bash
ssh user@192.168.11.77 "ls -la /usr/share/k8s/kafka/data"
# Doit afficher: kafka-0, kafka-1, kafka-2 (répertoires)
```

---

## 🔐 Sécurité

### Utilisateurs SASL/PLAIN

| Utilisateur | Mot de passe | Rôle |
|-------------|--------------|------|
| `kafka-admin` | `StryLWOcrsqdSxIJ88sAuAYHBJx839JqdTw` | Administrateur |
| `kafka-ui` | `KCF1TMJuMzkRhOa2pnT8Dl5GzTdpixf123` | Interface web |
| `schema-registry` | `StryLWOcrsqdSxIJ88sAuAYHBJx839JqdT` | Registre de schéma |

⚠️ **IMPORTANT**: Générer des mots de passe sécurisés avant production!

### Kubernetes Secrets
- Tous les credentials sont stockés dans `kafka-credentials` Secret
- ConfigMaps JAAS montées en lecture seule
- RBAC minimal appliqué

---

## 📊 Accès aux services

### Kafka UI (Dashboard Web)

**Option 1: NodePort (Production)**
```bash
# Obtenir l'IP d'un nœud K8s
kubectl get nodes -o wide

# Accéder à
http://<NODE_IP>:30080

# Credentials
Username: admin
Password: U6VbJ97S0PwLv0ftAGcisODSC98mQRt3
```

**Option 2: Port-forward (Développement)**
```bash
kubectl port-forward -n gnspd-kafka svc/kafka-ui 8080:8080
# http://localhost:8080
```

**Option 3: LoadBalancer (Cloud)**
```bash
kubectl get svc kafka-ui-lb -n gnspd-kafka -w
# Attendre l'EXTERNAL-IP, puis accéder à http://<IP>:80
```

### Schema Registry (API REST)

**Option 1: NodePort**
```bash
curl http://<NODE_IP>:30081/subjects
```

**Option 2: Port-forward**
```bash
kubectl port-forward -n gnspd-kafka svc/schema-registry 8081:8081
# curl http://localhost:8081/subjects
```

**Option 3: LoadBalancer**
```bash
curl http://<LOADBALANCER_IP>:8081/subjects
```

### Kafka Broker

**Interne (K8s)**: `kafka:9092` (SASL_PLAINTEXT)  
**NodePort (Production)**: `<NODE_IP>:30092`  
**LoadBalancer (Cloud)**: `<LOADBALANCER_IP>:9092`

---

Pour toutes les options d'accès détaillées, voir `SERVICES_ACCESS_GUIDE.md`

---

## 🔍 Troubleshooting

### Kafka pods en CrashLoopBackOff
```bash
kubectl logs -n gnspd-kafka kafka-0
# Vérifier: NFS connectivity, JAAS config, Secrets, storage permissions
```

### Pas d'espace disque
```bash
kubectl exec -it -n gnspd-kafka kafka-0 -- df -h
ssh user@192.168.11.77 "du -sh /usr/share/k8s/kafka/data"
```

### Erreurs SASL/PLAIN
```bash
# Vérifier les credentials
kubectl get secret kafka-credentials -n gnspd-kafka -o yaml

# Redéployer Kafka si changement
kubectl rollout restart statefulset/kafka -n gnspd-kafka
```

**Voir `DEPLOYMENT_GUIDE.md` pour le troubleshooting complet**

---

## 📈 Maintenance

### Backup des données
```bash
# Via NFS (méthode recommandée)
ssh user@192.168.11.77 "tar -czf /backup/kafka-backup.tar.gz \
  /usr/share/k8s/kafka/data"

# Via Kubernetes
kubectl cp gnspd-kafka/kafka-0:/var/lib/kafka/data ./backup/
```

### Augmenter les replicas
```bash
kubectl scale statefulset kafka -n gnspd-kafka --replicas=5
```

### Redéployer configuration
```bash
kubectl rollout restart statefulset/kafka -n gnspd-kafka
kubectl rollout status statefulset/kafka -n gnspd-kafka
```

---

## 📝 Versions utilisées

- **Kafka**: 7.5.0 (Confluent)
- **Schema Registry**: 7.5.0
- **Kafka UI**: v0.7.2
- **Kubernetes**: 1.20+
- **Date créé**: Février 2026

---

## 📞 Support et Documentation

1. **Guide complet**: Voir `DEPLOYMENT_GUIDE.md`
2. **Architecture**: Voir Architecture section ci-dessus
3. **Erreurs**: Consulter les logs
   ```bash
   kubectl logs -n gnspd-kafka <pod-name> -f
   kubectl describe -n gnspd-kafka pod <pod-name>
   ```

---

## 📜 Structure des fichiers

```
.
├── 00-namespace.yaml                 # Namespace
├── 01-secrets.yaml                   # Credentials utilisateurs
├── 01-secrets-updated.yaml           # JAAS secrets
├── 02-configmap.yaml                 # Env variables
├── 03-storage.yaml                   # PV/PVC NFS
├── 04-kafka-statefulset.yaml         # StatefulSet Kafka
├── 05-kafka-jaas-configmap.yaml      # JAAS server config
├── 06-rbac.yaml                      # ServiceAccount + RBAC
├── 07-schema-registry.yaml           # Schema Registry
├── 08-kafka-ui.yaml                  # Kafka UI dashboard
├── 09-kafka-cli.yaml                 # Kafka CLI tools
├── 10-kafka-client-jaas.yaml         # Client JAAS config
├── 11-ingress.yaml                   # Ingress (optionnel)
├── kustomization.yaml                # Kustomize config
├── deploy.sh                         # Script déploiement
├── DEPLOYMENT_GUIDE.md               # Guide détaillé
└── README.md                         # Ce fichier
```

---

**Créé avec ❤️ pour Kafka on Kubernetes**

Version 1.0 | Février 2026
