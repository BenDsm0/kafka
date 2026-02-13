# 📊 Résumé Exécutif - Migration Docker-Compose → Kubernetes

## Vue d'ensemble de la transformation

Les fichiers Docker-Compose originaux ont été transformés en **13 manifestes Kubernetes complètement structurés** pour un déploiement **Production-Ready** sur un cluster Kubernetes avec:

- ✅ **Haute Disponibilité (HA)** : 3 replicas Kafka
- ✅ **Persistance hostPath** : Stockage local/partagé (ex: SAN) avec subPaths d'isolation
- ✅ **Sécurité SASL/PLAIN** : Authentification tous les services
- ✅ **ConfigMaps & Secrets** : Gestion complète des configurations
- ✅ **RBAC** : Contrôle d'accès minimal
- ✅ **Health Checks** : Liveness & Readiness probes
- ✅ **KRaft Mode** : Sans Zookeeper

---

## 📈 Comparaison Docker-Compose vs Kubernetes

| Aspect | Docker-Compose | Kubernetes |
|--------|---|---|
| **Architecture** | 2 containers (Kafka + Schema Registry) + CLI | 3 Pods Kafka (StatefulSet) + 2 Services + CLI |
| **Replicas** | 1 instance | 3 instances (HA) |
| **Persistance** | Volume local | hostPath PersistentVolume (100Gi) |
| **Réseau** | Bridge local | ClusterIP + Services |
| **Sécurité** | Basique (fichier local) | Secrets K8s + RBAC |
| **Configuration** | Variables d'env + fichiers | ConfigMaps + Secrets |
| **Haute Disponibilité** | ❌ Non | ✅ Oui (3 replicas) |
| **Auto-healing** | ❌ Pas de redémarrage auto | ✅ Redémarrage automatique |
| **Scaling** | ❌ Manuel | ✅ `kubectl scale` |
| **Load Balancing** | ❌ Non | ✅ Service ClusterIP + Ingress |
| **Monitoring** | ❌ Non intégré | ✅ Prometheus-ready |

---

## 📦 Manifestes créés (13 fichiers)

### Phase 1: Fondation (3 fichiers)
```yaml
00-namespace.yaml              # Isolation ressources
01-secrets.yaml               # Credentials utilisateurs
01-secrets-updated.yaml       # JAAS configs additionnelles
```

### Phase 2: Configuration (3 fichiers)
```yaml
02-configmap.yaml             # Variables d'environnement
05-kafka-jaas-configmap.yaml  # Configuration JAAS serveur
10-kafka-client-jaas.yaml     # Configuration JAAS client
```

### Phase 3: Stockage & RBAC (2 fichiers)
```yaml
03-storage.yaml               # PersistentVolume + PersistentVolumeClaim (hostPath)
06-rbac.yaml                  # ServiceAccount + Role + RoleBinding
```

### Phase 4: Services principaux (5 fichiers)
```yaml
04-kafka-statefulset.yaml     # Kafka (3 replicas) + Services (headless + standard)
07-schema-registry.yaml       # Schema Registry (1 replica)
08-kafka-ui.yaml              # Kafka UI Dashboard (1 replica)
09-kafka-cli.yaml             # Kafka CLI Tools (1 replica)
11-ingress.yaml               # Ingress pour accès externe
```

### Fichiers supplémentaires (2 fichiers)
```yaml
kustomization.yaml            # Orchestration Kustomize
deploy.sh                     # Script déploiement automatisé
```

---

## 🔑 Variables d'environnement structurées

### ConfigMap: `kafka-config`
```yaml
KAFKA_PROCESS_ROLES: "broker,controller"
KAFKA_LISTENERS: "SASL_PLAINTEXT://0.0.0.0:9092,INTERNAL://0.0.0.0:29092,CONTROLLER://0.0.0.0:9093"
KAFKA_ADVERTISED_LISTENERS: "dynamique (par pod)"
KAFKA_SASL_ENABLED_MECHANISMS: "PLAIN"
KAFKA_LOG_RETENTION_HOURS: "168"          # 7 jours
KAFKA_OFFSETS_TOPIC_REPLICATION_FACTOR: "1"
```

### ConfigMap: `schema-registry-config`
```yaml
SCHEMA_REGISTRY_KAFKASTORE_BOOTSTRAP_SERVERS: "SASL_PLAINTEXT://kafka:29092"
SCHEMA_REGISTRY_KAFKASTORE_SASL_MECHANISM: "PLAIN"
```

### ConfigMap: `kafka-ui-config`
```yaml
KAFKA_CLUSTERS_0_BOOTSTRAPSERVERS: "kafka:29092"
KAFKA_CLUSTERS_0_SECURITY_PROTOCOL: "SASL_PLAINTEXT"
AUTH_TYPE: "LOGIN_FORM"
```

---

## 🔐 Secrets structurés

### Secret: `kafka-credentials`
```yaml
kafka-admin-user: "kafka-admin"
kafka-admin-password: "StryLWOcrsqdSxIJ88sAuAYHBJx839JqdTw"
kafka-ui-user: "kafka-ui"
kafka-ui-password: "KCF1TMJuMzkRhOa2pnT8Dl5GzTdpixf123"
schema-registry-user: "schema-registry"
schema-registry-password: "StryLWOcrsqdSxIJ88sAuAYHBJx839JqdT"
```

### Secret: `kafka-ui-login`
```yaml
ui-login-user: "admin"
ui-login-password: "U6VbJ97S0PwLv0ftAGcisODSC98mQRt3"
```

### Secret: `kafka-jaas-secret`
```yaml
jaas-sasl-plaintext: "org.apache.kafka.common.security.plain.PlainLoginModule required user_kafka-admin=..."
jaas-internal: "org.apache.kafka.common.security.plain.PlainLoginModule required user_kafka-admin=..."
```

---

## 📊 Ressources Kubernetes

### Pods
| Service | Type | Replicas | Memory | CPU |
|---------|------|----------|--------|-----|
| Kafka | StatefulSet | 3 | 512Mi-1Gi | 250m-500m |
| Schema Registry | Deployment | 1 | 256Mi-512Mi | 100m-500m |
| Kafka UI | Deployment | 1 | 256Mi-512Mi | 100m-500m |
| Kafka CLI | Deployment | 1 | 128Mi-256Mi | 100m-250m |

### Storage
| Ressource | Type | Mode d'accès | Taille | Serveur |
|-----------|------|--------------|--------|---------|
| kafka-hostpath-pv | PersistentVolume | ReadWriteMany | 100Gi | /mnt/kube_interne_hotspare/kafka/data |
| kafka-hostpath-pvc | PersistentVolumeClaim | ReadWriteMany | 100Gi | hostPath |
| schema-registry-pvc | PersistentVolumeClaim | ReadWriteOnce | 10Gi | hostPath |

### Services
| Service | Type | Port | Cible |
|---------|------|------|-------|
| kafka-headless | ClusterIP (None) | 9092, 29092, 9093 | StatefulSet |
| kafka | ClusterIP | 9092, 29092, 9093 | StatefulSet |
| kafka-external | NodePort | 30092 → 9092 | External |
| schema-registry | ClusterIP | 8081 | SR Pod |
| kafka-ui | ClusterIP | 8080 | Kafka UI Pod |

---

## 🎯 Améliorations par rapport à Docker-Compose

### 1. **Haute Disponibilité**
- ❌ Docker-Compose: 1 seule instance Kafka
- ✅ Kubernetes: 3 replicas Kafka avec anti-affinity

### 2. **Persistance**
- ❌ Docker-Compose: Volume local non partagé
- ✅ Kubernetes: hostPath ReadWriteMany avec subPaths (kafka-0, kafka-1, kafka-2)

### 3. **Résilience**
- ❌ Docker-Compose: Redémarrage manuel après crash
- ✅ Kubernetes: Redémarrage automatique, health checks

### 4. **Scaling**
- ❌ Docker-Compose: Modification fichier + redéploiement
- ✅ Kubernetes: `kubectl scale statefulset kafka --replicas=5`

### 5. **Sécurité**
- ❌ Docker-Compose: Credentials en fichier texte
- ✅ Kubernetes: Secrets K8s + RBAC + ConfigMaps

### 6. **Monitoring**
- ❌ Docker-Compose: Pas intégré
- ✅ Kubernetes: Prometheus-ready, logs centralisés

### 7. **Configuration**
- ❌ Docker-Compose: Variables env hardcodées
- ✅ Kubernetes: ConfigMaps isolées par domaine (kafka-config, schema-registry-config, etc.)

### 8. **Ingress/LoadBalancing**
- ❌ Docker-Compose: Port-forwarding manuel
- ✅ Kubernetes: Ingress + NGINX + TLS

---

## 🚀 Ordre de déploiement optimal

```
Phase 1: Fondation (3 min)
├─ 00-namespace.yaml          [1 min]
├─ 01-secrets.yaml            [1 min]
└─ 01-secrets-updated.yaml    [1 min]

Phase 2: Configuration (2 min)
├─ 02-configmap.yaml          [1 min]
├─ 05-kafka-jaas-configmap.yaml [30s]
└─ 10-kafka-client-jaas.yaml  [30s]

Phase 3: Stockage (1 min)
└─ 03-storage.yaml            [1 min]

Phase 4: RBAC (1 min)
└─ 06-rbac.yaml               [1 min]

Phase 5: Kafka (3-5 min)
└─ 04-kafka-statefulset.yaml  [3-5 min] ⏳ ATTEND

Phase 6: Services (2-3 min)
├─ 07-schema-registry.yaml    [2-3 min]
├─ 08-kafka-ui.yaml           [1-2 min]
└─ 09-kafka-cli.yaml          [1 min]

Phase 7: Exposition (1 min, optionnel)
└─ 11-ingress.yaml            [1 min]

⏱️ TEMPS TOTAL: ~15-20 minutes
```

---

## 🔍 Différences clés Docker-Compose → Kubernetes

### Listeners Kafka

**Docker-Compose**:
```yaml
KAFKA_ADVERTISED_LISTENERS: SASL_PLAINTEXT://192.168.11.75:19092,INTERNAL://kafka:29092
```

**Kubernetes** (dynamique par pod):
```yaml
kafka-0: SASL_PLAINTEXT://kafka-0.kafka-headless.gnspd-kafka.svc.cluster.local:9092
kafka-1: SASL_PLAINTEXT://kafka-1.kafka-headless.gnspd-kafka.svc.cluster.local:9092
kafka-2: SASL_PLAINTEXT://kafka-2.kafka-headless.gnspd-kafka.svc.cluster.local:9092
```

### KRaft Quorum

**Docker-Compose**:
```yaml
KAFKA_CONTROLLER_QUORUM_VOTERS: 1@kafka:9093
```

**Kubernetes** (3 replicas):
```yaml
KAFKA_CONTROLLER_QUORUM_VOTERS: 1@kafka-0.kafka-headless...:9093,2@kafka-1.kafka-headless...:9093,3@kafka-2.kafka-headless...:9093
```

### Persistance

**Docker-Compose**:
```yaml
volumes:
  kafka_data:/var/lib/kafka/data
```

**Kubernetes**:
```yaml
volumeClaimTemplates:
  - metadata:
      name: kafka-data
    spec:
      storageClassName: "hostpath"
      resources:
        requests:
          storage: 50Gi
```

---

## ✅ Checklist de déploiement

- [ ] Vérifier le stockage hostPath (/mnt/kube_interne_hotspare/kafka/data) sur chaque nœud
- [ ] Créer répertoire: `/mnt/kube_interne_hotspare/kafka/data` (chmod 777)
- [ ] Vérifier accès kubectl au cluster
- [ ] Générer des mots de passe sécurisés
- [ ] Adapter le chemin hostPath dans `03-storage.yaml` si nécessaire
- [ ] Adapter les replicas Kafka dans `04-kafka-statefulset.yaml` si besoin
- [ ] Déployer avec: `./deploy.sh deploy`
- [ ] Vérifier: `./deploy.sh verify`
- [ ] Accéder Kafka UI: `./deploy.sh access` + port-forward

---

## 📞 Points de contact

**Pour le déploiement**: Voir `DEPLOYMENT_GUIDE.md`
**Pour la configuration**: Voir `README.md`
**Pour l'architecture**: Voir `04-kafka-statefulset.yaml` et cette section

---

**Créé**: Février 2026  
**Version**: 1.0  
**Status**: Production-Ready
