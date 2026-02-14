# 🌐 Guide d'accès aux Services Kafka

## Ports disponibles

### NodePort (Accès direct sur les nœuds K8s)

| Service | Port Interne | NodePort | Accès |
|---------|--------------|----------|-------|
| **Kafka UI** | 8080 | **30280** | `http://<NODE_IP>:30280` |
| **Schema Registry** | 8081 | **30281** | `http://<NODE_IP>:30281` |
| **Kafka Broker** | 9092 | **30092** | `<NODE_IP>:30092` (SASL/PLAINTEXT) |
| **Kafka Controller** | 9093 | **30093** | `<NODE_IP>:30093` (KRaft) |

### LoadBalancer (Accès cloud - optionnel)

| Service | Type | Port Externe | Port Interne |
|---------|------|--------------|--------------|
| **Kafka UI LB** | LoadBalancer | 80 | 8080 |
| **Schema Registry LB** | LoadBalancer | 8081 | 8081 |
| **Kafka Broker LB** | LoadBalancer | 9092 | 9092 |

---

## 🔗 Accéder aux services

### 1️⃣ Kafka UI (Web Dashboard)

#### Méthode 1: Direct NodePort
```bash
# Trouver l'IP d'un nœud
kubectl get nodes -o wide

# Accéder à Kafka UI
http://<NODE_IP>:30280

# Credentials
Username: admin
Password: U6VbJ97S0PwLv0ftAGcisODSC98mQRt3
```

#### Méthode 2: Port-forward (développement)
```bash
kubectl port-forward -n gnspd-kafka svc/kafka-ui 8080:8080
# http://localhost:8080
```

#### Méthode 3: LoadBalancer (cloud)
```bash
# Obtenir l'IP du LoadBalancer
kubectl get svc kafka-ui-lb -n gnspd-kafka -w

# Accéder à
http://<LOADBALANCER_IP>:80
```

---

### 2️⃣ Schema Registry (API REST)

#### Méthode 1: Direct NodePort
```bash
# Obtenir l'IP du nœud
kubectl get nodes -o wide

# Tester l'API
curl http://<NODE_IP>:30281/subjects
```

#### Méthode 2: Port-forward (développement)
```bash
kubectl port-forward -n gnspd-kafka svc/schema-registry 8081:8081
# Tester: curl http://localhost:8081/subjects
```

#### Méthode 3: LoadBalancer (cloud)
```bash
# Obtenir l'IP du LoadBalancer
kubectl get svc schema-registry-lb -n gnspd-kafka -w

# Tester l'API
curl http://<LOADBALANCER_IP>:8081/subjects
```

---

### 3️⃣ Kafka Broker (Clients)

#### Méthode 1: Interne au cluster
```bash
# Depuis un pod K8s
kafka:9092           # SASL_PLAINTEXT (pour clients K8s)
```

#### Méthode 2: NodePort (production)
```bash
# IP du nœud Kafka
<NODE_IP>:30092

# Exemple: Connecter un producteur
kafka-console-producer --broker-list <NODE_IP>:30092 \
  --topic my-topic \
  --producer-property security.protocol=SASL_PLAINTEXT \
  --producer-property sasl.mechanism=PLAIN \
  --producer-property sasl.jaas.config='org.apache.kafka.common.security.plain.PlainLoginModule required username="kafka-admin" password="StryLWOcrsqdSxIJ88sAuAYHBJx839JqdTw";'
```

#### Méthode 3: LoadBalancer (cloud haute performance)
```bash
# Obtenir l'IP du LoadBalancer
kubectl get svc kafka-broker-lb -n gnspd-kafka -w

# La réponse affichera quelque chose comme:
# NAME               TYPE           CLUSTER-IP     EXTERNAL-IP      PORT(S)
# kafka-broker-lb    LoadBalancer   10.0.0.100     203.0.113.50     9092:30092/TCP

# Connecter un client avec <EXTERNAL-IP>:9092
```

---

### 4️⃣ Kafka CLI (Outils d'admin)

#### Accéder au conteneur
```bash
kubectl exec -it -n gnspd-kafka deployment/kafka-cli -- bash
```

#### Commandes utiles (une fois à l'intérieur)
```bash
# Lister les topics
kafka-topics --list --bootstrap-server kafka:29092

# Créer un topic
kafka-topics --create \
  --topic test-topic \
  --partitions 3 \
  --replication-factor 1 \
  --bootstrap-server kafka:29092

# Vérifier la configuration du quorum
kafka-metadata-quorum describe --bootstrap-server kafka:9093

# Vérifier les replicas
kafka-broker-api-versions --bootstrap-server kafka:29092
```

---

## 🏗️ Architecture de services

```
┌─────────────────────────────────────────────────────────────┐
│                    Services Kubernetes                       │
├─────────────────────────────────────────────────────────────┤
│                                                               │
│  INTERNE (ClusterIP)                                         │
│  ├─ kafka:9092 (SASL_PLAINTEXT)                             │
│  ├─ kafka:29092 (INTERNAL)                                  │
│  ├─ kafka:9093 (CONTROLLER)                                 │
│  ├─ schema-registry:8081                                    │
│  └─ kafka-ui:8080                                           │
│                                                               │
│  EXTERNE - NODEPORT                                          │
│  ├─ kafka-ui-nodeport:30280 → kafka-ui:8080               │
│  ├─ schema-registry-nodeport:30281 → sr:8081              │
│  ├─ kafka-broker-nodeport:30092 → kafka:9092              │
│  └─ kafka-controller-nodeport:30093 → kafka:9093          │
│                                                               │
│  EXTERNE - LOADBALANCER (optionnel)                         │
│  ├─ kafka-ui-lb (port 80 → 8080)                           │
│  ├─ schema-registry-lb (port 8081 → 8081)                  │
│  └─ kafka-broker-lb (port 9092 → 9092)                     │
│                                                               │
└─────────────────────────────────────────────────────────────┘
```

---

## 📝 Variables de Connexion Backend

Pour vos applications backend (**Spring Boot**, **Node.js**, **Python**, etc.) tournant **dans le cluster Kubernetes**, voici les variables à utiliser.

### Option A: Connexion Simple (PLAINTEXT)
*Recommandé pour les applications dans le même namespace ou cluster sécurisé.*

| Variable | Valeur |
|----------|--------|
| **BOOTSTRAP_SERVERS** | `kafka.gnspd-kafka.svc.cluster.local:29092` |
| **SECURITY_PROTOCOL** | `PLAINTEXT` |
| **SASL_MECHANISM** | *(Non requis)* |
| **USERNAME** | *(Non requis)* |
| **PASSWORD** | *(Non requis)* |

### Option B: Connexion Sécurisée (SASL_PLAINTEXT)
*Recommandé si l'application nécessite une authentification stricte.*

| Variable | Valeur |
|----------|--------|
| **BOOTSTRAP_SERVERS** | `kafka.gnspd-kafka.svc.cluster.local:9092` |
| **SECURITY_PROTOCOL** | `SASL_PLAINTEXT` |
| **SASL_MECHANISM** | `PLAIN` |
| **JAAS_CONFIG** | *(Voir format ci-dessous)* |
| **USERNAME** | `kafka-admin` |
| **PASSWORD** | `StryLWOcrsqdSxIJ88sAuAYHBJx839JqdTw` |

#### Format JAAS (Java/Spring)
```properties
sasl.jaas.config=org.apache.kafka.common.security.plain.PlainLoginModule required username="kafka-admin" password="StryLWOcrsqdSxIJ88sAuAYHBJx839JqdTw";
```

#### Format SASL (Clients standards)
- **User**: `kafka-admin`
- **Password**: `StryLWOcrsqdSxIJ88sAuAYHBJx839JqdTw`

---

## 📡 Connecter un client externe

### Python (aiokafka)
```python
from aiokafka import AIOKafkaProducer

producer = AIOKafkaProducer(
    bootstrap_servers=['<NODE_IP>:30092'],  # ou <LB_IP>:9092
    security_protocol="SASL_PLAINTEXT",
    sasl_mechanism="PLAIN",
    sasl_plain_username="kafka-admin",
    sasl_plain_password="StryLWOcrsqdSxIJ88sAuAYHBJx839JqdTw"
)
```

### Java (spring-kafka)
```properties
spring.kafka.bootstrap-servers=<NODE_IP>:30092
spring.kafka.security.protocol=SASL_PLAINTEXT
spring.kafka.properties.sasl.mechanism=PLAIN
spring.kafka.properties.sasl.jaas.config=org.apache.kafka.common.security.plain.PlainLoginModule required username="kafka-admin" password="StryLWOcrsqdSxIJ88sAuAYHBJx839JqdTw";
```

### Go (sarama)
```go
config := sarama.NewConfig()
config.Net.SASL.Enable = true
config.Net.SASL.Mechanism = sarama.PlainTypeName
config.Net.SASL.User = "kafka-admin"
config.Net.SASL.Password = "StryLWOcrsqdSxIJ88sAuAYHBJx839JqdTw"

producer, _ := sarama.NewSyncProducer(
    []string{"<NODE_IP>:30092"},  // ou <LB_IP>:9092
    config,
)
```

### Node.js (kafkajs)
```javascript
const { Kafka } = require('kafkajs');

const kafka = new Kafka({
  clientId: 'my-app',
  brokers: ['<NODE_IP>:30092'],  // ou <LB_IP>:9092
  ssl: false,
  sasl: {
    mechanism: 'plain',
    username: 'kafka-admin',
    password: 'StryLWOcrsqdSxIJ88sAuAYHBJx839JqdTw',
  },
});
```

---

## 🔍 Vérifier les services

### Lister tous les services
```bash
kubectl get svc -n gnspd-kafka
```

### Obtenir les détails
```bash
kubectl describe svc kafka-ui-nodeport -n gnspd-kafka
kubectl describe svc kafka-broker-nodeport -n gnspd-kafka
```

### Obtenir les LoadBalancer IPs (s'ils existent)
```bash
kubectl get svc -n gnspd-kafka -o wide | grep -E "(LoadBalancer|NodePort)"
```

### Tester la connectivité
```bash
# Tester Kafka UI
curl -v http://<NODE_IP>:30280

# Tester Schema Registry
curl -v http://<NODE_IP>:30281/subjects

# Tester Kafka Broker (telnet)
telnet <NODE_IP> 30092
```

---

## ⚡ Commandes rapides

### Port-forward (développement)
```bash
# Kafka UI
kubectl port-forward -n gnspd-kafka svc/kafka-ui 8080:8080 &

# Schema Registry
kubectl port-forward -n gnspd-kafka svc/schema-registry 8081:8081 &

# Tous à la fois
kubectl port-forward -n gnspd-kafka svc/kafka-ui 8080:8080 &
kubectl port-forward -n gnspd-kafka svc/schema-registry 8081:8081 &
kubectl port-forward -n gnspd-kafka svc/kafka 29092:29092 &
```

### Arrêter port-forward
```bash
pkill -f "kubectl port-forward"
```

### Watch LoadBalancer status
```bash
kubectl get svc -n gnspd-kafka -w
```

---

## 🌍 Accès NodePort par environnement

### Environnement On-Premise
```bash
# 1. Trouver l'IP d'un nœud K8s
kubectl get nodes -o wide
# Exemple output: <NODE_NAME>   Ready   <IP>
# Kafka UI: http://<IP>:30280

# 2. Depuis un client externe
curl http://<NODE_IP>:30280
curl http://<NODE_IP>:30281/subjects
telnet <NODE_IP> 30092
```

### Environnement Cloud (AWS)
```bash
# Les nœuds ont des IP publiques
kubectl get nodes -o wide

# Ou utiliser le LoadBalancer (recommandé)
kubectl get svc kafka-ui-lb -n gnspd-kafka
# EXTERNAL-IP sera l'adresse du LB
```

### Environnement Cloud (Azure/GCP)
```bash
# Les nœuds ont des IP publiques
kubectl get nodes -o wide

# Ou utiliser le LoadBalancer
kubectl get svc kafka-ui-lb -n gnspd-kafka
# Attendre que EXTERNAL-IP ne soit plus <pending>
```

---

## 📊 Comparaison des approches

| Approche | Avantages | Inconvénients | Cas d'usage |
|----------|-----------|--------------|-----------|
| **ClusterIP** | Sécurisé, interne | Pas d'accès externe | Pods K8s uniquement |
| **NodePort** | Simple, direct | Ouvre port sur tous les nœuds | Dev, test, on-premise |
| **LoadBalancer** | Performance, haute disponibilité | Coûts cloud, plus complexe | Production cloud |
| **Port-forward** | Facile, sécurisé | Temporaire, manuel | Développement local |

---

**Version**: 1.0  
**Date**: Février 2026
