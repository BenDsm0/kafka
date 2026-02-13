#!/bin/bash

###############################################################################
# Kafka Stack on Kubernetes - Deployment Script
# This script deploys the complete Kafka stack with HA and hostPath storage
###############################################################################

set -e  # Exit on any error

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Functions
print_header() {
    echo -e "${BLUE}========================================${NC}"
    echo -e "${BLUE}$1${NC}"
    echo -e "${BLUE}========================================${NC}"
}

print_success() {
    echo -e "${GREEN}✓ $1${NC}"
}

print_error() {
    echo -e "${RED}✗ $1${NC}"
}

print_warning() {
    echo -e "${YELLOW}⚠ $1${NC}"
}

print_info() {
    echo -e "${BLUE}ℹ $1${NC}"
}

# Check prerequisites
check_prerequisites() {
    print_header "Checking Prerequisites"
    
    # Check kubectl
    if ! command -v kubectl &> /dev/null; then
        print_error "kubectl not found. Please install kubectl."
        exit 1
    fi
    print_success "kubectl is installed"
    
    # Check cluster connection
    if ! kubectl cluster-info &> /dev/null; then
        print_error "Cannot connect to Kubernetes cluster"
        exit 1
    fi
    print_success "Connected to Kubernetes cluster"
    
    # Check if all manifest files exist
    local manifests=(
        "00-namespace.yaml"
        "01-secrets.yaml"
        "01-secrets-updated.yaml"
        "02-configmap.yaml"
        "03-storage.yaml"
        "04-kafka-statefulset.yaml"
        "05-kafka-jaas-configmap.yaml"
        "06-rbac.yaml"
        "07-schema-registry.yaml"
        "08-kafka-ui.yaml"
        "09-kafka-cli.yaml"
        "10-kafka-client-jaas.yaml"
    )
    
    for manifest in "${manifests[@]}"; do
        if [ ! -f "$manifest" ]; then
            print_error "Missing manifest: $manifest"
            exit 1
        fi
    done
    print_success "All manifest files found"
}

# Deploy Kafka stack
deploy_kafka_stack() {
    print_header "Deploying Kafka Stack"
    
    print_info "Step 1/7: Creating namespace..."
    kubectl apply -f 00-namespace.yaml
    sleep 2
    
    print_info "Step 2/7: Creating secrets..."
    kubectl apply -f 01-secrets.yaml
    kubectl apply -f 01-secrets-updated.yaml
    sleep 2
    
    print_info "Step 3/7: Creating ConfigMaps..."
    kubectl apply -f 02-configmap.yaml
    kubectl apply -f 05-kafka-jaas-configmap.yaml
    kubectl apply -f 10-kafka-client-jaas.yaml
    sleep 2
    
    print_info "Step 4/7: Creating storage (PV/PVC)..."
    kubectl apply -f 03-storage.yaml
    sleep 2
    
    print_info "Step 5/7: Creating RBAC..."
    kubectl apply -f 06-rbac.yaml
    sleep 2
    
    print_info "Step 6/7: Deploying Kafka StatefulSet..."
    kubectl apply -f 04-kafka-statefulset.yaml
    
    print_warning "Waiting for Kafka to be ready (this may take 2-3 minutes)..."
    if kubectl wait --for=condition=Ready pod -l app=kafka -n gnspd-kafka --timeout=300s; then
        print_success "Kafka cluster is ready"
    else
        print_error "Kafka cluster failed to start"
        return 1
    fi
    sleep 5
    
    print_info "Step 7/7: Deploying supporting services..."
    kubectl apply -f 07-schema-registry.yaml
    kubectl apply -f 08-kafka-ui.yaml
    kubectl apply -f 09-kafka-cli.yaml
    
    print_success "Kafka stack deployed successfully"
}

# Verify deployment
verify_deployment() {
    print_header "Verifying Deployment"
    
    print_info "Checking pod status..."
    local all_ready=true
    
    # Check Kafka pods
    local kafka_pods=$(kubectl get pods -n gnspd-kafka -l app=kafka -o jsonpath='{.items[*].metadata.name}')
    for pod in $kafka_pods; do
        local status=$(kubectl get pod -n gnspd-kafka $pod -o jsonpath='{.status.conditions[?(@.type=="Ready")].status}')
        if [ "$status" = "True" ]; then
            print_success "Pod $pod is Ready"
        else
            print_warning "Pod $pod is not Ready yet"
            all_ready=false
        fi
    done
    
    # Check Schema Registry
    local sr_pod=$(kubectl get pods -n gnspd-kafka -l app=schema-registry -o jsonpath='{.items[0].metadata.name}' 2>/dev/null)
    if [ -n "$sr_pod" ]; then
        local sr_status=$(kubectl get pod -n gnspd-kafka $sr_pod -o jsonpath='{.status.conditions[?(@.type=="Ready")].status}' 2>/dev/null)
        if [ "$sr_status" = "True" ]; then
            print_success "Schema Registry is Ready"
        else
            print_warning "Schema Registry is not Ready yet"
            all_ready=false
        fi
    fi
    
    # Check Kafka UI
    local ui_pod=$(kubectl get pods -n gnspd-kafka -l app=kafka-ui -o jsonpath='{.items[0].metadata.name}' 2>/dev/null)
    if [ -n "$ui_pod" ]; then
        local ui_status=$(kubectl get pod -n gnspd-kafka $ui_pod -o jsonpath='{.status.conditions[?(@.type=="Ready")].status}' 2>/dev/null)
        if [ "$ui_status" = "True" ]; then
            print_success "Kafka UI is Ready"
        else
            print_warning "Kafka UI is not Ready yet"
            all_ready=false
        fi
    fi
    
    # Check PV/PVC
    print_info "Checking storage..."
    local pvc_status=$(kubectl get pvc -n gnspd-kafka -o jsonpath='{.items[*].status.phase}')
    if echo "$pvc_status" | grep -q "Bound"; then
        print_success "PersistentVolumeClaims are Bound"
    else
        print_warning "Some PersistentVolumeClaims are not Bound"
    fi
    
    if [ "$all_ready" = true ]; then
        print_success "All services are ready!"
        return 0
    else
        print_warning "Some services are still starting. Check with: kubectl get pods -n gnspd-kafka"
        return 1
    fi
}

# Show access information
show_access_info() {
    print_header "Access Information"
    
    print_info "Port-forward to Kafka UI:"
    echo "  kubectl port-forward -n gnspd-kafka svc/kafka-ui 8080:8080"
    echo "  URL: http://localhost:8080"
    echo "  Credentials: admin / U6VbJ97S0PwLv0ftAGcisODSC98mQRt3"
    
    print_info "Port-forward to Schema Registry:"
    echo "  kubectl port-forward -n gnspd-kafka svc/schema-registry 8081:8081"
    echo "  URL: http://localhost:8081"
    
    print_info "Access Kafka CLI:"
    echo "  kubectl exec -it -n gnspd-kafka deployment/kafka-cli -- bash"
    
    print_info "View logs:"
    echo "  kubectl logs -n gnspd-kafka kafka-0 -f"
    echo "  kubectl logs -n gnspd-kafka deployment/schema-registry -f"
    echo "  kubectl logs -n gnspd-kafka deployment/kafka-ui -f"
    
    print_info "Get all resources:"
    echo "  kubectl get all -n gnspd-kafka"
}

# Cleanup function
cleanup() {
    print_header "Cleanup"
    
    read -p "Are you sure you want to delete the entire Kafka stack? (y/N): " -n 1 -r
    echo
    if [[ $REPLY =~ ^[Yy]$ ]]; then
        print_warning "Deleting Kafka stack..."
        kubectl delete namespace gnspd-kafka --ignore-not-found
        print_success "Kafka stack deleted"
    else
        print_info "Cleanup cancelled"
    fi
}

# Main script
main() {
    local command="${1:-deploy}"
    
    case "$command" in
        deploy)
            check_prerequisites
            deploy_kafka_stack
            sleep 30  # Wait a bit more before verification
            verify_deployment
            show_access_info
            ;;
        verify)
            verify_deployment
            ;;
        access)
            show_access_info
            ;;
        cleanup)
            cleanup
            ;;
        *)
            echo "Usage: $0 {deploy|verify|access|cleanup}"
            echo ""
            echo "Commands:"
            echo "  deploy   - Deploy the Kafka stack (default)"
            echo "  verify   - Verify the deployment"
            echo "  access   - Show access information"
            echo "  cleanup  - Delete the Kafka stack"
            exit 1
            ;;
    esac
}

# Run main function
main "$@"
