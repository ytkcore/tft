# RKE2 Kubernetes on AWS - Layered Architecture (v2)

이 프로젝트는 인프라를 독립적인 레이어(스택)로 분리하여 관리합니다.

## 📁 디렉토리 구조

```
rke2-terraform-layered-v2/
├── shared/                    # 공통 설정
│   ├── variables.tf          # 공통 변수
│   └── backend.tf.example    # Remote state 백엔드 예제
├── 1-network/                # 네트워크 레이어
│   ├── main.tf
│   ├── vpc.tf
│   ├── security_groups.tf
│   ├── iam.tf
│   └── outputs.tf
├── 2-bastion/                # Bastion 레이어 (SSM 기반) 🆕
│   ├── main.tf
│   ├── bastion.tf
│   ├── security_group.tf
│   ├── vpc_endpoints.tf
│   ├── iam.tf
│   └── outputs.tf
├── 3-kubernetes/             # Kubernetes 레이어
│   ├── main.tf
│   ├── control_plane.tf
│   ├── worker_nodes.tf
│   ├── load_balancer.tf
│   └── outputs.tf
└── 4-database/               # 데이터베이스 레이어
    ├── main.tf
    ├── rds.tf
    └── outputs.tf
```

## 🎯 레이어별 책임

### Layer 1: Network (Foundation)
- VPC 및 서브넷
- Internet Gateway, NAT Gateway
- Route Tables
- Security Groups (기본 틀)
- IAM 역할 (Control Plane, Worker)
- VPC Flow Logs

**의존성**: 없음

### Layer 2: Bastion (Access Layer) 🆕
- **SSM Session Manager 기반 접근** (기본)
- SSH 접근 (선택적, 기본 비활성화)
- VPC Endpoints (SSM, EC2Messages, SSMMessages)
- 관리 도구 (kubectl, helm, aws-cli)
- CloudWatch Logs

**의존성**: Layer 1 (Network)

**특징**:
- ✅ SSM-only 접근으로 보안 강화
- ✅ SSH 키 관리 불필요 (기본)
- ✅ 유사시 SSH 활성화 가능
- ✅ VPC Endpoints로 프라이빗 접근

### Layer 3: Kubernetes
- RKE2 Control Plane 노드
- RKE2 Worker 노드
- Network Load Balancer (API)
- Application Load Balancer (Ingress)
- Auto Scaling (옵션)

**의존성**: Layer 1 (Network), Layer 2 (Bastion)

### Layer 4: Database
- RDS PostgreSQL (Primary)
- RDS Read Replica
- Backup 설정
- Secrets Manager

**의존성**: Layer 1 (Network)

## 🔐 Bastion 접근 방법

### 기본 방식: SSM Session Manager (권장)

```bash
# 1. Bastion에 SSM으로 연결
aws ssm start-session \
    --target i-xxxxxxxxxxxxx \
    --region ap-northeast-2

# 2. Control Plane 노드로 SSH
ssh ubuntu@10.0.11.x
```

### 긴급 상황: SSH 활성화

```hcl
# 2-bastion/terraform.tfvars
enable_ssh_access = true
ssh_allowed_cidrs = ["YOUR_IP/32"]
```

```bash
terraform apply

# SSH로 접근
ssh -i ssh-keys/bastion-key.pem ec2-user@BASTION_PUBLIC_IP
```

## 🚀 배포 순서

### 1. 공통 설정

```bash
# S3 버킷 생성 (Terraform state 저장용)
aws s3api create-bucket \
    --bucket my-terraform-state-rke2 \
    --region ap-northeast-2 \
    --create-bucket-configuration LocationConstraint=ap-northeast-2

# S3 버전 관리 활성화
aws s3api put-bucket-versioning \
    --bucket my-terraform-state-rke2 \
    --versioning-configuration Status=Enabled

# DynamoDB 테이블 생성 (State locking용)
aws dynamodb create-table \
    --table-name terraform-state-lock \
    --attribute-definitions AttributeName=LockID,AttributeType=S \
    --key-schema AttributeName=LockID,KeyType=HASH \
    --billing-mode PAY_PER_REQUEST \
    --region ap-northeast-2
```

### 2. Layer 1: Network 배포

```bash
cd 1-network

# Backend 설정
cp backend.tf.example backend.tf
vi backend.tf  # bucket 이름 확인/수정

# 변수 설정
cp terraform.tfvars.example terraform.tfvars
vi terraform.tfvars

# 배포
terraform init
terraform plan
terraform apply
```

### 3. Layer 2: Bastion 배포 🆕

```bash
cd ../2-bastion

# Backend 설정
cp backend.tf.example backend.tf
vi backend.tf

# 변수 설정
cp terraform.tfvars.example terraform.tfvars
vi terraform.tfvars  # enable_ssh_access = false (기본값)

# 배포
terraform init
terraform plan
terraform apply

# Bastion에 연결
INSTANCE_ID=$(terraform output -raw bastion_instance_id)
aws ssm start-session --target $INSTANCE_ID --region ap-northeast-2
```

### 4. Layer 3: Kubernetes 배포

```bash
cd ../3-kubernetes

# Backend 설정
cp backend.tf.example backend.tf
vi backend.tf

# 변수 설정
cp terraform.tfvars.example terraform.tfvars
vi terraform.tfvars

# 배포
terraform init
terraform plan
terraform apply
```

### 5. Layer 4: Database 배포 (선택사항)

```bash
cd ../4-database

# Backend 설정
cp backend.tf.example backend.tf
vi backend.tf

# 변수 설정
cp terraform.tfvars.example terraform.tfvars
vi terraform.tfvars

# 배포
terraform init
terraform plan
terraform apply
```

## 🔄 업데이트 시나리오

### Kubernetes 노드만 스케일링

```bash
cd 3-kubernetes
# terraform.tfvars에서 worker_count 수정
terraform plan
terraform apply
# ✅ Network, Bastion, Database는 영향받지 않음
```

### Bastion SSH 긴급 활성화

```bash
cd 2-bastion
# terraform.tfvars 수정
# enable_ssh_access = true
# ssh_allowed_cidrs = ["YOUR_IP/32"]
terraform apply
# ✅ 다른 레이어는 영향받지 않음
```

### 보안 그룹 규칙 변경

```bash
cd 1-network
# security_groups.tf 수정
terraform plan
terraform apply
# ✅ Bastion, Kubernetes, Database는 재생성되지 않음
```

## 🗑️ 삭제 순서

리소스 간 의존성 때문에 역순으로 삭제해야 합니다:

```bash
# 1. Database 삭제
cd 4-database
terraform destroy

# 2. Kubernetes 삭제
cd ../3-kubernetes
terraform destroy

# 3. Bastion 삭제
cd ../2-bastion
terraform destroy

# 4. Network 삭제
cd ../1-network
terraform destroy
```

## 💡 장점

### v1 대비 개선사항

1. **Bastion 분리**: 
   - 독립적인 접근 레이어
   - SSM 기반으로 보안 강화
   - SSH 키 관리 불필요

2. **보안 강화**:
   - SSH 기본 비활성화
   - VPC Endpoints로 프라이빗 통신
   - 최소 권한 원칙

3. **유연한 접근 제어**:
   - 평시: SSM only
   - 긴급: SSH 활성화
   - 즉시 전환 가능

### 전체 장점

1. **독립적 관리**: 각 레이어를 독립적으로 업데이트
2. **팀 분리**: 네트워크팀, 접근제어팀, 쿠버네티스팀, 데이터팀 분리
3. **빠른 변경**: 필요한 레이어만 apply
4. **State 격리**: Terraform state 충돌 방지
5. **롤백 용이**: 특정 레이어만 롤백 가능
6. **보안 강화**: 레이어별 권한 분리

## 🔐 SSM Session Manager 사용법

### 기본 연결

```bash
# Bastion에 연결
aws ssm start-session \
    --target $(terraform -chdir=2-bastion output -raw bastion_instance_id) \
    --region ap-northeast-2
```

### Port Forwarding (Control Plane SSH)

```bash
# 로컬 포트로 포워딩
aws ssm start-session \
    --target $(terraform -chdir=2-bastion output -raw bastion_instance_id) \
    --document-name AWS-StartPortForwardingSession \
    --parameters '{"portNumber":["22"],"localPortNumber":["2222"]}'

# 다른 터미널에서
ssh -i 3-kubernetes/ssh-keys/rke2-key.pem -p 2222 ubuntu@localhost
```

### kubeconfig 다운로드

```bash
# 1. Bastion에 SSM으로 연결
aws ssm start-session --target BASTION_INSTANCE_ID

# 2. Bastion에서 Control Plane으로 접근
ssh ubuntu@CONTROL_PLANE_IP

# 3. kubeconfig 복사
sudo cat /etc/rancher/rke2/rke2.yaml

# 4. 로컬에 저장하고 서버 주소 수정
```

## 🔧 트러블슈팅

### SSM 연결 실패

```bash
# 1. SSM Agent 상태 확인
aws ssm describe-instance-information \
    --filters "Key=InstanceIds,Values=i-xxxxx"

# 2. IAM 역할 확인
aws iam get-instance-profile --instance-profile-name bastion-profile

# 3. VPC Endpoints 확인
aws ec2 describe-vpc-endpoints
```

### SSH 긴급 활성화

```bash
cd 2-bastion
cat > terraform.tfvars << EOF
enable_ssh_access = true
ssh_allowed_cidrs = ["$(curl -s ifconfig.me)/32"]
EOF
terraform apply
```

## 📚 참고 자료

- [AWS Systems Manager Session Manager](https://docs.aws.amazon.com/systems-manager/latest/userguide/session-manager.html)
- [RKE2 Documentation](https://docs.rke2.io/)
- [Kubernetes Best Practices](https://kubernetes.io/docs/concepts/security/)
- [AWS VPC Endpoints](https://docs.aws.amazon.com/vpc/latest/privatelink/vpc-endpoints.html)

## 🆚 버전 비교

| 기능 | v1 | v2 |
|-----|----|----|
| Bastion 레이어 | Kubernetes와 통합 | 독립 레이어 |
| 접근 방식 | SSH 기본 | SSM 기본 |
| SSH | 항상 활성화 | 선택적 활성화 |
| VPC Endpoints | 없음 | SSM 전용 |
| 보안 수준 | 중간 | 높음 |

## 라이선스

MIT License
