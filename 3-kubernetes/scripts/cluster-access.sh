#!/bin/bash
# RKE2 클러스터 접근 헬퍼 스크립트

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(dirname "$SCRIPT_DIR")"

# 색상 정의
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

function print_info() {
    echo -e "${GREEN}[INFO]${NC} $1"
}

function print_warn() {
    echo -e "${YELLOW}[WARN]${NC} $1"
}

function print_error() {
    echo -e "${RED}[ERROR]${NC} $1"
}

function check_terraform() {
    if ! command -v terraform &> /dev/null; then
        print_error "Terraform이 설치되어 있지 않습니다."
        exit 1
    fi
}

function get_terraform_output() {
    local output_name=$1
    cd "$PROJECT_DIR"
    terraform output -raw "$output_name" 2>/dev/null || echo ""
}

function setup_kubeconfig() {
    print_info "kubeconfig 다운로드 중..."
    
    local bastion_ip=$(get_terraform_output "bastion_public_ip")
    local control_plane_ip=$(get_terraform_output "control_plane_bootstrap_private_ip")
    local nlb_dns=$(get_terraform_output "control_plane_nlb_dns")
    local ssh_key=$(get_terraform_output "ssh_private_key_path")
    
    if [[ -z "$bastion_ip" ]] || [[ -z "$control_plane_ip" ]] || [[ -z "$nlb_dns" ]]; then
        print_error "Terraform outputs를 가져올 수 없습니다. 먼저 인프라를 배포하세요."
        exit 1
    fi
    
    print_info "SSH Key: $ssh_key"
    print_info "Bastion IP: $bastion_ip"
    print_info "Control Plane IP: $control_plane_ip"
    
    # kubeconfig 다운로드
    scp -i "$ssh_key" \
        -o StrictHostKeyChecking=no \
        -o UserKnownHostsFile=/dev/null \
        -o ProxyJump=ubuntu@$bastion_ip \
        ubuntu@$control_plane_ip:/etc/rancher/rke2/rke2.yaml \
        "$PROJECT_DIR/kubeconfig.yaml"
    
    # 서버 주소 수정
    sed -i.bak "s|https://127.0.0.1:6443|https://$nlb_dns:6443|g" "$PROJECT_DIR/kubeconfig.yaml"
    
    print_info "kubeconfig가 다운로드되었습니다: $PROJECT_DIR/kubeconfig.yaml"
    print_info "다음 명령으로 사용하세요:"
    echo ""
    echo "  export KUBECONFIG=$PROJECT_DIR/kubeconfig.yaml"
    echo "  kubectl get nodes"
}

function connect_bastion() {
    print_info "Bastion 호스트에 연결 중..."
    
    local bastion_ip=$(get_terraform_output "bastion_public_ip")
    local ssh_key=$(get_terraform_output "ssh_private_key_path")
    
    if [[ -z "$bastion_ip" ]]; then
        print_error "Bastion IP를 가져올 수 없습니다."
        exit 1
    fi
    
    ssh -i "$ssh_key" \
        -o StrictHostKeyChecking=no \
        -o UserKnownHostsFile=/dev/null \
        ubuntu@$bastion_ip
}

function connect_control_plane() {
    print_info "Control Plane 노드에 연결 중..."
    
    local bastion_ip=$(get_terraform_output "bastion_public_ip")
    local control_plane_ip=$(get_terraform_output "control_plane_bootstrap_private_ip")
    local ssh_key=$(get_terraform_output "ssh_private_key_path")
    
    if [[ -z "$bastion_ip" ]] || [[ -z "$control_plane_ip" ]]; then
        print_error "필요한 정보를 가져올 수 없습니다."
        exit 1
    fi
    
    ssh -i "$ssh_key" \
        -o StrictHostKeyChecking=no \
        -o UserKnownHostsFile=/dev/null \
        -J ubuntu@$bastion_ip \
        ubuntu@$control_plane_ip
}

function show_cluster_info() {
    print_info "클러스터 정보:"
    echo ""
    echo "Bastion Public IP:       $(get_terraform_output 'bastion_public_ip')"
    echo "Kubernetes API Endpoint: $(get_terraform_output 'kubernetes_api_endpoint')"
    echo "Ingress ALB DNS:         $(get_terraform_output 'ingress_alb_dns')"
    echo "RDS Primary Endpoint:    $(get_terraform_output 'rds_primary_endpoint')"
    echo "RDS Replica Endpoint:    $(get_terraform_output 'rds_replica_endpoint')"
    echo ""
}

function show_help() {
    cat << EOF
RKE2 클러스터 접근 헬퍼 스크립트

사용법:
  $0 [command]

Commands:
  kubeconfig       kubeconfig 다운로드 및 설정
  bastion          Bastion 호스트에 SSH 연결
  control-plane    Control Plane 노드에 SSH 연결
  info             클러스터 정보 출력
  help             이 도움말 표시

예제:
  $0 kubeconfig        # kubeconfig 다운로드
  $0 bastion           # Bastion에 연결
  $0 control-plane     # Control Plane에 연결
  $0 info              # 클러스터 정보 확인
EOF
}

# Main
check_terraform

case "${1:-}" in
    kubeconfig)
        setup_kubeconfig
        ;;
    bastion)
        connect_bastion
        ;;
    control-plane)
        connect_control_plane
        ;;
    info)
        show_cluster_info
        ;;
    help|--help|-h)
        show_help
        ;;
    *)
        print_error "알 수 없는 명령: $1"
        echo ""
        show_help
        exit 1
        ;;
esac
