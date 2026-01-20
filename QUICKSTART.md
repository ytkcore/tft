# RKE2 Layered Infrastructure v2 - Quick Start Guide

## 🚀 빠른 시작 (5분 만에 시작하기)

### 1. 사전 준비

```bash
# S3 버킷 생성
aws s3api create-bucket \
    --bucket my-terraform-state-rke2 \
    --region ap-northeast-2 \
    --create-bucket-configuration LocationConstraint=ap-northeast-2

# S3 버전 관리 활성화
aws s3api put-bucket-versioning \
    --bucket my-terraform-state-rke2 \
    --versioning-configuration Status=Enabled

# DynamoDB 테이블 생성
aws dynamodb create-table \
    --table-name terraform-state-lock \
    --attribute-definitions AttributeName=LockID,AttributeType=S \
    --key-schema AttributeName=LockID,KeyType=HASH \
    --billing-mode PAY_PER_REQUEST \
    --region ap-northeast-2
```

### 2. Network 배포 (2분)

```bash
cd 1-network
cp backend.tf.example backend.tf
cp terraform.tfvars.example terraform.tfvars
terraform init && terraform apply -auto-approve
```

### 3. Bastion 배포 (2분) - SSM Only

```bash
cd ../2-bastion
cp backend.tf.example backend.tf
cp terraform.tfvars.example terraform.tfvars
terraform init && terraform apply -auto-approve
```

### 4. Bastion 접속 테스트

```bash
# Instance ID 가져오기
BASTION_ID=$(terraform output -raw bastion_instance_id)

# SSM으로 연결
aws ssm start-session --target $BASTION_ID --region ap-northeast-2
```

성공하면 다음과 같은 화면이 나타납니다:

```
╔════════════════════════════════════════════════════════════╗
║     RKE2 Kubernetes Cluster - Bastion Host (SSM)          ║
║     Cluster: rke2-cluster                                  ║
╚════════════════════════════════════════════════════════════╝

🔐 Access Method: AWS Systems Manager (SSM) Session Manager
   ✅ SSH Access: DISABLED (SSM-only)
```

### 5. Kubernetes 배포 (10-15분)

```bash
cd ../3-kubernetes
cp backend.tf.example backend.tf
cp terraform.tfvars.example terraform.tfvars
terraform init && terraform apply -auto-approve
```

### 6. kubeconfig 다운로드

```bash
# 1. Control Plane IP 가져오기
CONTROL_PLANE_IP=$(terraform output -raw control_plane_bootstrap_private_ip)

# 2. Bastion에 연결
aws ssm start-session --target $BASTION_ID

# 3. Bastion 안에서
ssh ubuntu@$CONTROL_PLANE_IP
sudo cat /etc/rancher/rke2/rke2.yaml

# 4. 로컬에 저장하고 서버 주소 수정
```

## 🔐 SSH 긴급 활성화 (2분)

문제 발생 시 SSH를 활성화할 수 있습니다:

```bash
cd 2-bastion

# terraform.tfvars 수정
cat > terraform.tfvars << EOF
aws_region   = "ap-northeast-2"
project_name = "rke2-cluster"
state_bucket = "my-terraform-state-rke2"

# SSH 활성화
enable_ssh_access = true
ssh_allowed_cidrs = ["$(curl -s ifconfig.me)/32"]

enable_vpc_endpoints = true
EOF

# 적용
terraform apply -auto-approve

# SSH로 연결
SSH_KEY=$(terraform output -raw ssh_private_key_path)
BASTION_IP=$(terraform output -raw bastion_public_ip)
ssh -i $SSH_KEY ec2-user@$BASTION_IP
```

## 📊 상태 확인

### Network Layer

```bash
cd 1-network
terraform output
```

### Bastion Layer

```bash
cd 2-bastion
terraform output

# 주요 출력값
# - bastion_instance_id
# - access_method (SSM Only 또는 SSM+SSH)
# - ssm_connect_command
```

### Kubernetes Layer

```bash
cd 3-kubernetes
terraform output

# 주요 출력값
# - kubernetes_api_endpoint
# - control_plane_private_ips
# - worker_private_ips
```

## 🔄 일반적인 작업

### Worker 노드 추가

```bash
cd 3-kubernetes
# terraform.tfvars에서 worker_count 수정
terraform apply
```

### Bastion SSH 비활성화 (보안 복구)

```bash
cd 2-bastion
# terraform.tfvars 수정
enable_ssh_access = false
terraform apply
```

### 전체 삭제

```bash
# 역순으로 삭제
cd 4-database && terraform destroy -auto-approve
cd ../3-kubernetes && terraform destroy -auto-approve
cd ../2-bastion && terraform destroy -auto-approve
cd ../1-network && terraform destroy -auto-approve
```

## 🛠️ 문제 해결

### SSM 연결 안 될 때

```bash
# 1. SSM Agent 상태 확인
aws ssm describe-instance-information \
    --instance-information-filter-list key=InstanceIds,valueSet=$BASTION_ID

# 2. 3-5분 대기 후 재시도
# (인스턴스가 부팅 중일 수 있음)

# 3. VPC Endpoints 확인
aws ec2 describe-vpc-endpoints \
    --filters "Name=tag:Name,Values=*ssm*"
```

### Kubernetes 노드가 Ready 안 될 때

```bash
# Bastion에서
ssh ubuntu@CONTROL_PLANE_IP
sudo journalctl -u rke2-server -f
```

## 📝 체크리스트

배포 전:
- [ ] AWS CLI 설정 완료
- [ ] Terraform 설치 (>= 1.5.0)
- [ ] S3 버킷 생성
- [ ] DynamoDB 테이블 생성

배포 후:
- [ ] Network layer 배포 완료
- [ ] Bastion SSM 연결 성공
- [ ] Kubernetes 클러스터 배포 완료
- [ ] kubeconfig 다운로드
- [ ] `kubectl get nodes` 성공

## 🎯 다음 단계

1. **애플리케이션 배포**
   ```bash
   kubectl create deployment nginx --image=nginx
   kubectl expose deployment nginx --port=80 --type=LoadBalancer
   ```

2. **모니터링 설치**
   ```bash
   helm repo add prometheus-community https://prometheus-community.github.io/helm-charts
   helm install prometheus prometheus-community/kube-prometheus-stack
   ```

3. **Ingress Controller**
   ```bash
   helm repo add ingress-nginx https://kubernetes.github.io/ingress-nginx
   helm install ingress-nginx ingress-nginx/ingress-nginx
   ```

## 📞 지원

문제 발생 시:
1. README.md 참조
2. Terraform logs 확인: `terraform plan -out=tfplan`
3. AWS CloudWatch Logs 확인

Happy Clustering! 🚀
