# Guide de Déploiement Kafka sur Kubernetes (HA avec NFS)

## 📋 Table des matières
1. [Architecture](#architecture)
2. [Prérequis](#prérequis)
3. [Ordre de déploiement](#ordre-de-déploiement)
4. [Configuration](#configuration)
5. [Vérification](#vérification)
6. [Troubleshooting](#troubleshooting)

---

## 🏗️ Architecture

### Composants déployés

```
┌─────────────────────────────────────────────────────────────┐
│                    gnspd-kafka Namespace                    │
├─────────────────────────────────────────────────────────────┤
│                                                               │
│  ┌──────────────────────────────────────────────────────┐   │
│  │      Kafka StatefulSet (3 replicas - HA)             │   │
│  │  kafka-0.kafka-headless  ←→ NFS PV (/kafka-0)       │   │
│  │  kafka-1.kafka-headless  ←→ NFS PV (/kafka-1)       │   │
│  │  kafka-2.kafka-headless  ←→ NFS PV (/kafka-2)       │   │
│  │                                                        │   │
│  │  Listeners:                                           │   │
│  │    - SASL_PLAINTEXT://0.0.0.0:9092  (external)      │   │
│  │    - INTERNAL://0.0.0.0:29092       (inter-broker)  │   │
│  │    - CONTROLLER://0.0.0.0:9093      (KRaft)         │   │
│  └──────────────────────────────────────────────────────┘   │
│                                                               │
│  ┌──────────────────────┐  ┌──────────────────┐            │
│  │  Schema Registry     │  │   Kafka UI       │            │
│  │  Port: 8081          │  │   Port: 8080     │            │
│  │  (1 replica)         │  │   (1 replica)    │            │
│  └──────────────────────┘  └──────────────────┘            │
│                                                               │
│  ┌──────────────────────────────────────────────────────┐   │
│  │      Kafka CLI (Tools Container)                      │   │
│  │      - Admin tools                                    │   │
│  │      - Topic management                              │   │
│  │      - Consumer/Producer testing                      │   │
│  └──────────────────────────────────────────────────────┘   │
│                                                               │
│  ┌──────────────────────────────────────────────────────┐   │
│  │            Persistent Storage (NFS)                   │   │
│  │  Server: 192.168.11.77:/usr/share/k8s/kafka/data    │   │
│  │  Access Mode: ReadWriteMany                           │   │
│  │  Size: 100Gi                                          │   │
│  └──────────────────────────────────────────────────────┘   │
│                                                               │
└─────────────────────────────────────────────────────────────┘
```

### Sécurité (SASL/PLAIN)

- **Mécanisme**: SASL/PLAIN
- **Utilisateurs**:
  - `kafka-admin` → Administrateur cluster
  - `kafka-ui` → Interface web
  - `schema-registry` → Registre de schéma
- **Credentials**: Stockés dans K8s Secrets
- **JAAS Config**: ConfigMaps montés en lecture seule

---

## 📦 Prérequis

### Cluster Kubernetes
- Version: v1.20+
- CNI réseau fonctionnel
- Kubectl configuré et accessible

### NFS Server
- IP: `192.168.11.77`
- Chemin export: `/usr/share/k8s/kafka/data`
- Permissions: 777 ou propriétaire UID 1000
- Espace disque: Minimum 100Gi recommandé

```bash
# Sur le serveur NFS, vérifier/créer le répertoire
sudo mkdir -p /usr/share/k8s/kafka/data
sudo chmod 777 /usr/share/k8s/kafka/data
sudo chown nobody:nogroup /usr/share/k8s/kafka/data

# Vérifier /etc/exports
cat /etc/exports
# Doit contenir:
# /usr/share/k8s/kafka/data *(rw,sync,no_subtree_check,no_root_squash)

# Redémarrer NFS si nécessaire
sudo systemctl restart nfs-server
```

### Client NFS sur les nœuds K8s
```bash
# Chaque nœud doit avoir les outils NFS
sudo apt-get install nfs-common -y

# Vérifier la connexion
sudo showmount -e 192.168.11.77
```

---

## 🚀 Ordre de Déploiement

### 1. Déployer dans cet ordre (CRITIQUE)

```bash
# 1. Namespace
kubectl apply -f 00-namespace.yaml

# 2. Secrets (credentials)
kubectl apply -f 01-secrets.yaml
kubectl apply -f 01-secrets-updated.yaml

# 3. ConfigMaps (variables d'environnement)
kubectl apply -f 02-configmap.yaml
kubectl apply -f 05-kafka-jaas-configmap.yaml
kubectl apply -f 10-kafka-client-jaas.yaml

# 4. Storage (CRITICAL - avant Kafka)
kubectl apply -f 03-storage.yaml

# 5. RBAC & ServiceAccounts
kubectl apply -f 06-rbac.yaml

# 6. Kafka StatefulSet
kubectl apply -f 04-kafka-statefulset.yaml

# 7. Attendre que Kafka soit prêt
kubectl wait --for=condition=Ready pod -l app=kafka -n gnspd-kafka --timeout=300s

# 8. Schema Registry & Kafka UI
kubectl apply -f 07-schema-registry.yaml
kubectl apply -f 08-kafka-ui.yaml

# 9. Kafka CLI (tools)
kubectl apply -f 09-kafka-cli.yaml

# 10. External Services (NodePort + LoadBalancer)
kubectl apply -f 11-services-external.yaml
```

### 2. Déploiement complet en une seule commande

```bash
kubectl apply -f 00-namespace.yaml && \
kubectl apply -f 01-secrets.yaml && \
kubectl apply -f 01-secrets-updated.yaml && \
kubectl apply -f 02-configmap.yaml && \
kubectl apply -f 03-storage.yaml && \
kubectl apply -f 05-kafka-jaas-configmap.yaml && \
kubectl apply -f 06-rbac.yaml && \
kubectl apply -f 04-kafka-statefulset.yaml && \
sleep 60 && \
kubectl apply -f 07-schema-registry.yaml && \
kubectl apply -f 08-kafka-ui.yaml && \
kubectl apply -f 09-kafka-cli.yaml && \
kubectl apply -f 10-kafka-client-jaas.yaml && \
kubectl apply -f 11-ingress.yaml
```

---

## ⚙️ Configuration

### Variables modifiables

#### 1. **Replicas Kafka** (04-kafka-statefulset.yaml)
```yaml
spec:
  replicas: 3  # Modifier pour HA ou single-node
```

#### 2. **Ressources** (CPU/Memory)

**Kafka StatefulSet**:
```yaml
resources:
  requests:
    memory: "512Mi"      # Minimum 512Mi
    cpu: "250m"          # Minimum 250m
  limits:
    memory: "1Gi"        # Maximum 1Gi
    cpu: "500m"
```

**Schema Registry** (07-schema-registry.yaml):
```yaml
resources:
  requests:
    memory: "256Mi"
    cpu: "100m"
  limits:
    memory: "512Mi"
    cpu: "500m"
```

#### 3. **NFS Server** (03-storage.yaml)

Modifier l'IP et le chemin NFS:
```yaml
nfs:
  server: "192.168.11.77"                    # Votre serveur NFS
  path: "/usr/share/k8s/kafka/data"         # Votre export NFS
```

#### 4. **Taille de stockage** (03-storage.yaml)
```yaml
capacity:
  storage: 100Gi  # Modifier selon besoin
resources:
  requests:
    storage: 100Gi
```

#### 5. **Retention des logs** (02-configmap.yaml)
```yaml
KAFKA_LOG_RETENTION_HOURS: "168"   # 7 jours
KAFKA_LOG_RETENTION_BYTES: "-1"    # Illimité
KAFKA_LOG_CLEANUP_POLICY: "delete" # ou "compact"
```

#### 6. **Credentials** (01-secrets.yaml)

⚠️ **IMPORTANT**: Générer des mots de passe sécurisés!

```bash
# Générer mots de passe sécurisés
openssl rand -base64 32  # Pour chaque utilisateur
```

---

## ✅ Vérification

### 1. Vérifier les Pods

```bash
# Tous les pods du namespace
kubectl get pods -n gnspd-kafka

# Attendre que tous soient Ready
kubectl wait --for=condition=Ready pod -l app=kafka -n gnspd-kafka --timeout=300s

# Logs du premier pod Kafka
kubectl logs -n gnspd-kafka kafka-0 -f
```

### 2. Vérifier le cluster Kafka

```bash
# Accéder au CLI container
kubectl exec -it -n gnspd-kafka deployment/kafka-cli -- bash

# Lister les topics
kafka-topics --list \
  --bootstrap-server kafka:29092 \
  --command-config /etc/kafka/jaas.conf

# Vérifier la configuration de quorum (KRaft)
kafka-broker-api-versions --bootstrap-server kafka:29092
```

### 3. Vérifier les PV et PVC

```bash
# Voir les volumes
kubectl get pv -n gnspd-kafka
kubectl get pvc -n gnspd-kafka

# Vérifier les permissions NFS
ssh user@192.168.11.77 "ls -la /usr/share/k8s/kafka/data"
# Doit montrer: kafka-0, kafka-1, kafka-2
```

### 4. Accéder à Kafka UI

#### Option A: Port-forward
```bash
kubectl port-forward -n gnspd-kafka svc/kafka-ui 8080:8080

# Ouvrir dans le navigateur: http://localhost:8080
# Credentials: admin / U6VbJ97S0PwLv0ftAGcisODSC98mQRt3
```

#### Option B: Ingress
```bash
# Si Ingress NGINX est installé
kubectl port-forward -n gnspd-kafka svc/kafka-ui 8080:8080 &
# Puis naviguer à http://kafka-ui.example.com (après DNS)
```

### 5. Accéder à Schema Registry

```bash
kubectl port-forward -n gnspd-kafka svc/schema-registry 8081:8081

# Tester l'API
curl http://localhost:8081/subjects
```

---

## 🔍 Troubleshooting

### Problème 1: Kafka pods en CrashLoopBackOff

**Symptômes**: Pods Kafka ne démarrent pas
```bash
kubectl logs -n gnspd-kafka kafka-0
```

**Solutions**:
1. Vérifier NFS:
```bash
# Sur le nœud K8s
mount | grep kafka
sudo mount -t nfs 192.168.11.77:/usr/share/k8s/kafka/data /mnt/test
sudo umount /mnt/test
```

2. Vérifier les permissions Secrets:
```bash
kubectl get secrets -n gnspd-kafka
kubectl describe secret kafka-credentials -n gnspd-kafka
```

3. Vérifier les ConfigMaps:
```bash
kubectl describe configmap kafka-jaas-config -n gnspd-kafka
```

### Problème 2: Pas d'espace disque NFS

**Symptômes**: Kafka écrit mais ne crée pas d'autres logs
```bash
ssh user@192.168.11.77 "df -h /usr/share/k8s/kafka/data"
```

**Solution**: Augmenter l'espace ou nettoyer les données anciennes

### Problème 3: Erreurs JAAS/SASL

**Symptômes**: "Authentication failed" dans les logs
```
org.apache.kafka.common.errors.SaslAuthenticationException: Authentication failed
```

**Solutions**:
1. Vérifier les credentials dans les Secrets:
```bash
kubectl get secret kafka-credentials -n gnspd-kafka -o yaml
```

2. Vérifier la ConfigMap JAAS:
```bash
kubectl get configmap kafka-jaas-config -n gnspd-kafka -o yaml
```

3. Redéployer les Secrets:
```bash
kubectl delete secret kafka-credentials -n gnspd-kafka
kubectl apply -f 01-secrets.yaml
kubectl rollout restart statefulset/kafka -n gnspd-kafka
```

### Problème 4: Schema Registry ne se connecte pas à Kafka

**Symptômes**: Schema Registry en CrashLoopBackOff
```bash
kubectl logs -n gnspd-kafka deployment/schema-registry
```

**Vérifier**:
```bash
# Variables d'environnement
kubectl describe deployment schema-registry -n gnspd-kafka | grep -A 20 "Environment:"

# Secret utilisé
kubectl get secret kafka-credentials -n gnspd-kafka -o yaml | grep schema-registry
```

### Problème 5: Données NFS perdues après redémarrage

**Cause**: PersistentVolume mal configuré
```bash
# Vérifier la politique de réclamation
kubectl get pv kafka-nfs-pv -n gnspd-kafka -o yaml | grep -i reclaim
```

**Solution**: Assurer que `persistentVolumeReclaimPolicy: Retain`

---

## 📊 Monitoring et Maintenance

### Vérifier la santé du cluster

```bash
# Accéder à Kafka CLI
kubectl exec -it -n gnspd-kafka deployment/kafka-cli -- bash

# Vérifier les brokers
kafka-metadata-quorum describe --bootstrap-server kafka:9093

# Vérifier les topics
kafka-topics --describe --bootstrap-server kafka:29092

# Vérifier les replicas en sync
kafka-broker-api-versions --bootstrap-server kafka:29092
```

### Backup des données

```bash
# Via NFS (recommandé)
ssh user@192.168.11.77 "tar -czf /backup/kafka-data-$(date +%Y%m%d).tar.gz \
  /usr/share/k8s/kafka/data"

# Via Kubernetes
kubectl cp gnspd-kafka/kafka-0:/var/lib/kafka/data ./kafka-backup/
```

### Scaling

```bash
# Augmenter les replicas Kafka
kubectl scale statefulset kafka -n gnspd-kafka --replicas=5

# Vérifier le progès
kubectl get statefulset kafka -n gnspd-kafka -w

# Réduire
kubectl scale statefulset kafka -n gnspd-kafka --replicas=3
```

---

## 🔐 Sécurité

### Générer des credentials sécurisés

```bash
#!/bin/bash
# Générer 32 caractères base64
for user in kafka-admin kafka-ui schema-registry; do
  echo "$user: $(openssl rand -base64 32)"
done
```

### Mettre à jour les credentials

```bash
# Éditer le Secret
kubectl edit secret kafka-credentials -n gnspd-kafka

# Redéployer Kafka (rolling restart)
kubectl rollout restart statefulset/kafka -n gnspd-kafka

# Vérifier le redémarrage
kubectl get pods -n gnspd-kafka -w
```

### Activer TLS (optionnel, avancé)

Pour activer TLS/SSL:
1. Générer les certificats (Let's Encrypt recommandé)
2. Créer les keystores/truststores
3. Modifier la configuration KAFKA_LISTENER_SECURITY_PROTOCOL_MAP
4. Redéployer

---

## 📝 Fichiers manifestes

| Fichier | Ordre | Description |
|---------|-------|-------------|
| `00-namespace.yaml` | 1 | Namespace `gnspd-kafka` |
| `01-secrets.yaml` | 2 | Secrets credentials |
| `01-secrets-updated.yaml` | 2 | JAAS secrets supplémentaires |
| `02-configmap.yaml` | 3 | ConfigMaps variables |
| `03-storage.yaml` | 4 | PV & PVC NFS |
| `05-kafka-jaas-configmap.yaml` | 3 | JAAS server config |
| `06-rbac.yaml` | 5 | RBAC & ServiceAccounts |
| `04-kafka-statefulset.yaml` | 6 | StatefulSet Kafka (3 replicas) |
| `07-schema-registry.yaml` | 7 | Deployment Schema Registry |
| `08-kafka-ui.yaml` | 8 | Deployment Kafka UI |
| `09-kafka-cli.yaml` | 9 | Deployment Kafka CLI |
| `10-kafka-client-jaas.yaml` | 3 | Client JAAS config |
| `11-ingress.yaml` | 10 | Ingress (optional) |

---

## 📞 Support

Pour tout problème:
1. Consulter les logs: `kubectl logs -n gnspd-kafka <pod-name>`
2. Vérifier les events: `kubectl describe -n gnspd-kafka pod <pod-name>`
3. Valider la configuration NFS sur le serveur
4. Vérifier la connectivité réseau inter-pods

---

**Date**: Février 2026  
**Version**: 1.0  
**Kafka**: 7.5.0 (Confluent)
