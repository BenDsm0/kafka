# 📑 Index complet des manifestes Kafka Kubernetes

## 📂 Structure du déploiement

```
manifests/
├── MANIFESTS DE DÉPLOIEMENT (13 fichiers)
│   ├── 00-namespace.yaml                  (114 octets)
│   ├── 01-secrets.yaml                    (855 octets)
│   ├── 01-secrets-updated.yaml            (813 octets)
│   ├── 02-configmap.yaml                  (2.2K)
│   ├── 03-storage.yaml                    (1.1K)
│   ├── 04-kafka-statefulset.yaml          (8.1K) ⭐ CENTRAL
│   ├── 05-kafka-jaas-configmap.yaml       (454 octets)
│   ├── 06-rbac.yaml                       (1.1K)
│   ├── 07-schema-registry.yaml            (4.4K)
│   ├── 08-kafka-ui.yaml                   (4.6K)
│   ├── 09-kafka-cli.yaml                  (2.4K)
│   ├── 10-kafka-client-jaas.yaml          (359 octets)
│   └── 11-ingress.yaml                    (1.2K)
│
├── ORCHESTRATION (1 fichier)
│   └── kustomization.yaml                 (1.5K)
│
├── AUTOMATION (1 fichier)
│   └── deploy.sh                          (7.8K) ⭐ SCRIPT
│
└── DOCUMENTATION (4 fichiers)
    ├── README.md                          (6K) ⭐ START HERE
    ├── DEPLOYMENT_GUIDE.md                (15K) ⭐ DÉTAILLÉ
    ├── EXECUTIVE_SUMMARY.md               (Résumé comparatif)
    └── INDEX.md                           (Ce fichier)
```

## 🎯 Guide par cas d'usage

### 🚀 Je veux déployer rapidement
1. Lire: `README.md` (sections Quick Start)
2. Exécuter: `./deploy.sh deploy`
3. Accéder: `./deploy.sh access`

### 📚 Je veux comprendre l'architecture
1. Lire: `DEPLOYMENT_GUIDE.md` (section Architecture)
2. Lire: `EXECUTIVE_SUMMARY.md` (comparaison)
3. Examiner: `04-kafka-statefulset.yaml` (StatefulSet principal)

### ⚙️ Je veux personnaliser le déploiement
1. Lire: `DEPLOYMENT_GUIDE.md` (section Configuration)
2. Modifier: Les fichiers manifestes selon besoins
3. Valider: `kubectl apply --dry-run=client -f <file>`

### 🔍 J'ai une erreur
1. Consulter: `DEPLOYMENT_GUIDE.md` (section Troubleshooting)
2. Vérifier les logs: `kubectl logs -n gnspd-kafka <pod>`
3. Utiliser le script: `./deploy.sh verify`

### 🔐 Je veux implémenter la sécurité
1. Lire: `DEPLOYMENT_GUIDE.md` (section Sécurité)
2. Générer: Mots de passe sécurisés (openssl)
3. Mettre à jour: `01-secrets.yaml`

## 📋 Détail de chaque manifeste

### 1️⃣ `00-namespace.yaml` (114 octets) - Fondation
**Crée**: Namespace `gnspd-kafka`
**Dépendances**: Aucune
**Contient**:
- Namespace avec labels
```yaml
apiVersion: v1
kind: Namespace
metadata:
  name: gnspd-kafka
  labels:
    name: gnspd-kafka
    app: kafka-stack
```
**Après déploiement**: `kubectl get ns gnspd-kafka`

---

### 2️⃣ `01-secrets.yaml` (855 octets) - Credentials
**Crée**: Secret `kafka-credentials` + Secret `kafka-ui-login`
**Dépendances**: `00-namespace.yaml`
**Contient**:
- kafka-admin-user/password
- kafka-ui-user/password
- schema-registry-user/password
- ui-login-user/password (Kafka UI dashboard)

**Usage**: Injecté dans les pods via `valueFrom.secretKeyRef`

**⚠️ SÉCURITÉ**: Générer des mots de passe avant production!
```bash
openssl rand -base64 32
```

---

### 3️⃣ `01-secrets-updated.yaml` (813 octets) - JAAS Secrets
**Crée**: Secret `kafka-jaas-secret`
**Dépendances**: `00-namespace.yaml`
**Contient**:
- jaas-sasl-plaintext: Config SASL pour listener SASL_PLAINTEXT
- jaas-internal: Config SASL pour listener INTERNAL

**Usage**: Monté en tant que ConfigMap dans les pods Kafka

---

### 4️⃣ `02-configmap.yaml` (2.2K) - Env Variables
**Crée**: 3 ConfigMaps
- `kafka-config` (Kafka)
- `schema-registry-config` (SR)
- `kafka-ui-config` (UI)

**Dépendances**: `00-namespace.yaml`
**Contient**:
- Listeners Kafka
- SASL/PLAIN settings
- Log retention
- Replication factors
- SR et UI configurations

**Usage**: Référencées via `valueFrom.configMapKeyRef`

---

### 5️⃣ `03-storage.yaml` (1.1K) - Persistance
**Crée**:
- `kafka-hostpath-pv`: PersistentVolume hostPath (100Gi)
- `kafka-hostpath-pvc`: PersistentVolumeClaim (100Gi)
- `schema-registry-pvc`: PersistentVolumeClaim (10Gi)

**Dépendances**: `00-namespace.yaml`
**Configuration du stockage hostPath requise**:
- Chemin: `/mnt/kube_interne_hotspare/kafka/data`

**⚠️ CRITIQUE AVANT DÉPLOIEMENT**:
```bash
sudo mkdir -p /mnt/kube_interne_hotspare/kafka/data && chmod 777 /mnt/kube_interne_hotspare/kafka/data
```

---

### 6️⃣ `04-kafka-statefulset.yaml` (8.1K) - Kafka Broker ⭐
**Crée**:
- Service headless `kafka-headless`
- Service ClusterIP `kafka`
- StatefulSet `kafka` (3 replicas)

**Dépendances**: 
- `01-secrets.yaml`
- `02-configmap.yaml`
- `03-storage.yaml`
- `05-kafka-jaas-configmap.yaml`
- `06-rbac.yaml`

**Contient**:
- 3 pods Kafka (kafka-0, kafka-1, kafka-2)
- Listeners: SASL_PLAINTEXT (9092), INTERNAL (29092), CONTROLLER (9093)
- KRaft quorum configuration
- hostPath persistence avec subPaths (kafka-0, kafka-1, kafka-2)
- Health checks (liveness + readiness)
- Resource limits
- Pod anti-affinity

**Configuration dynamique**:
- Node ID = pod ordinal (1, 2, 3)
- Advertised listeners = pod hostname
- JAAS config = Secret montée

---

### 7️⃣ `05-kafka-jaas-configmap.yaml` (454 octets) - JAAS Server
**Crée**: ConfigMap `kafka-jaas-config`
**Dépendances**: `00-namespace.yaml`
**Contient**:
```
KafkaServer {
  org.apache.kafka.common.security.plain.PlainLoginModule required
  user_kafka-admin="..."
  user_kafka-ui="..."
  user_schema-registry="...";
};
```

**Usage**: Monté dans `/etc/kafka/kafka_server_jaas.conf` dans les pods Kafka

---

### 8️⃣ `06-rbac.yaml` (1.1K) - Sécurité
**Crée**:
- ServiceAccount `kafka`
- Role `kafka`
- RoleBinding `kafka`

**Dépendances**: `00-namespace.yaml`
**Permissions**:
- pods: get, list, watch
- services: get, list
- configmaps: get, list
- secrets: get, list

**Usage**: Assigné au StatefulSet Kafka

---

### 9️⃣ `07-schema-registry.yaml` (4.4K) - Schema Registry
**Crée**:
- Service `schema-registry` (ClusterIP:8081)
- Deployment `schema-registry` (1 replica)
- ServiceAccount `schema-registry`

**Dépendances**:
- `02-configmap.yaml`
- `01-secrets.yaml`
- `04-kafka-statefulset.yaml` (dépend de Kafka)

**Contient**:
- SR image 7.5.0
- Config SASL/PLAIN vers Kafka
- Health checks HTTP
- Resource limits

**Accès**: `http://localhost:8081/subjects` (après port-forward)

---

### 🔟 `08-kafka-ui.yaml` (4.6K) - Web Dashboard
**Crée**:
- Service `kafka-ui` (ClusterIP:8080)
- Deployment `kafka-ui` (1 replica)
- ServiceAccount `kafka-ui`

**Dépendances**:
- `02-configmap.yaml`
- `01-secrets.yaml`
- `04-kafka-statefulset.yaml`

**Contient**:
- Kafka UI image v0.7.2
- Login form authentication
- Cluster connection config
- Schema Registry integration
- Health checks

**Accès**: `http://localhost:8080` (admin/pwd)

---

### 1️⃣1️⃣ `09-kafka-cli.yaml` (2.4K) - Admin Tools
**Crée**:
- Deployment `kafka-cli` (1 replica)
- ServiceAccount `kafka-cli`

**Dépendances**: `10-kafka-client-jaas.yaml`

**Contient**:
- Kafka CLI image 7.5.0
- JAAS client config
- Environment pour admin

**Utilisation**:
```bash
kubectl exec -it -n gnspd-kafka deployment/kafka-cli -- bash
kafka-topics --list --bootstrap-server kafka:29092
```

---

### 1️⃣2️⃣ `10-kafka-client-jaas.yaml` (359 octets) - Client JAAS
**Crée**: ConfigMap `kafka-client-jaas-config`
**Dépendances**: `00-namespace.yaml`
**Contient**:
```
KafkaClient {
  org.apache.kafka.common.security.plain.PlainLoginModule required
  username="kafka-admin"
  password="...";
};
```

**Usage**: Monté dans `/etc/kafka/jaas.conf` dans CLI pod

---

### 1️⃣3️⃣ `11-ingress.yaml` (1.2K) - Exposition externe (optionnel)
**Crée**:
- Ingress `kafka-ingress`
- Service NodePort `kafka-external`

**Dépendances**: `04-kafka-statefulset.yaml`, `07-schema-registry.yaml`, `08-kafka-ui.yaml`

**Contient**:
- Routes HTTP/HTTPS pour UI et SR
- TLS (si cert-manager présent)
- NodePort pour accès Kafka externe (port 30092)

**⚠️ OPTIONNEL**: Requiert NGINX Ingress Controller

---

## 🔧 Fichiers de support

### `kustomization.yaml`
**Type**: Kustomize orchestration
**Contient**:
- Ordre d'application des ressources
- Namespace commun
- Labels/Annotations globaux
- Configuration des replicas

**Usage**:
```bash
kubectl apply -k .
```

---

### `deploy.sh`
**Type**: Script bash automatisé
**Fonctions**:
- ✅ Vérifier les prérequis
- ✅ Déployer dans l'ordre
- ✅ Vérifier le statut
- ✅ Afficher les accès
- ✅ Nettoyer les ressources

**Usage**:
```bash
./deploy.sh deploy    # Déployer
./deploy.sh verify    # Vérifier
./deploy.sh access    # Infos d'accès
./deploy.sh cleanup   # Supprimer
```

---

## 📚 Documentation

### `README.md` - Principal (6K)
**Contient**:
- Vue d'ensemble du projet
- Structure des fichiers
- Quick Start (3 méthodes)
- Prérequis
- Vérification
- Configuration personnalisée

**À lire en premier** ⭐

---

### `DEPLOYMENT_GUIDE.md` - Complet (15K)
**Contient**:
- Architecture détaillée
- Prérequis hostPath
- Ordre de déploiement pas-à-pas
- Configuration de tous les paramètres
- Vérification complète
- Troubleshooting détaillé
- Monitoring & maintenance

**À lire pour une compréhension complète** ⭐

---

### `EXECUTIVE_SUMMARY.md` - Résumé
**Contient**:
- Transformation Docker-Compose → Kubernetes
- Comparaison avant/après
- Détail de tous les manifestes
- Variables d'environnement structurées
- Secrets structurés
- Ressources Kubernetes
- Améliorations par rapport à Docker-Compose

**À lire pour la justification technique**

---

### `INDEX.md` - Ce fichier
**Contient**:
- Guide par cas d'usage
- Détail de chaque manifeste
- Structure du projet
- Quick reference

---

## ⚡ Commandes rapides

### Déployer
```bash
# Avec script (recommandé)
./deploy.sh deploy

# Avec kubectl manuel
kubectl apply -f 00-namespace.yaml
kubectl apply -f 01-secrets.yaml 01-secrets-updated.yaml
kubectl apply -f 02-configmap.yaml 05-kafka-jaas-configmap.yaml 10-kafka-client-jaas.yaml
kubectl apply -f 03-storage.yaml
kubectl apply -f 06-rbac.yaml
kubectl apply -f 04-kafka-statefulset.yaml
kubectl wait --for=condition=Ready pod -l app=kafka -n gnspd-kafka --timeout=300s
kubectl apply -f 07-schema-registry.yaml 08-kafka-ui.yaml 09-kafka-cli.yaml

# Avec Kustomize
kubectl apply -k .
```

### Vérifier
```bash
# Pods
kubectl get pods -n gnspd-kafka

# Services
kubectl get svc -n gnspd-kafka

# PV/PVC
kubectl get pv,pvc -n gnspd-kafka

# Logs
kubectl logs -n gnspd-kafka kafka-0 -f
kubectl logs -n gnspd-kafka deployment/schema-registry -f

# Description
kubectl describe -n gnspd-kafka pod kafka-0
```

### Accéder
```bash
# Kafka UI
kubectl port-forward -n gnspd-kafka svc/kafka-ui 8080:8080
# http://localhost:8080 (admin/pwd)

# Schema Registry
kubectl port-forward -n gnspd-kafka svc/schema-registry 8081:8081
# http://localhost:8081/subjects

# Kafka CLI
kubectl exec -it -n gnspd-kafka deployment/kafka-cli -- bash
```

### Nettoyer
```bash
# Avec script
./deploy.sh cleanup

# Avec kubectl
kubectl delete namespace gnspd-kafka
```

---

## 📊 Résumé des ressources

| Ressource | Nom | Type | Replicas | Port |
|-----------|-----|------|----------|------|
| Kafka | kafka | StatefulSet | 3 | 9092, 29092, 9093 |
| Schema Registry | schema-registry | Deployment | 1 | 8081 |
| Kafka UI | kafka-ui | Deployment | 1 | 8080 |
| Kafka CLI | kafka-cli | Deployment | 1 | N/A |
| Namespace | gnspd-kafka | Namespace | 1 | N/A |

---

## ✅ Checklist de déploiement

1. [ ] Lire `README.md`
2. [ ] Vérifier le stockage (/mnt/kube_interne_hotspare/kafka/data)
3. [ ] Vérifier kubectl connecté au cluster
4. [ ] Générer mots de passe sécurisés
5. [ ] Adapter le chemin hostPath dans `03-storage.yaml` si nécessaire
6. [ ] Exécuter: `./deploy.sh deploy`
7. [ ] Attendre 3-5 minutes
8. [ ] Exécuter: `./deploy.sh verify`
9. [ ] Exécuter: `./deploy.sh access` pour les infos

---

**Version**: 1.0  
**Date**: Février 2026  
**Status**: Production-Ready ✅
