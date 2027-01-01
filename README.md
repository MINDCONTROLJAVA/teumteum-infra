# teumteum-infra

Multi-Cloud Infrastructure-as-Code & GitOps repository for **teumteum** (**OCI Primary + AWS Cold DR**).

## 1. 아키텍처 개요

```text
                        [ Cloudflare DNS / Edge ]
                          |                  |
            (평상시 Primary)                    (DR 전환 시 Failover)
                          v                  v
  +-------------------------------+    +---------------------------------------------+
  |  OCI ARM64 VM (Primary)       |    |  AWS VPC ap-northeast-2 (Cold DR)           |
  |  - Single-node k3s (ARM64)    |    |  VPC: 10.0.0.0/16 (평소 terraform destroy)  |
  |  - Ingress / cert-manager     |    |                                             |
  |  - Argo CD (GitOps)           |    |  [Public Subnet 10.0.1.0/24]                |
  |  - Vault + VSO                |    |   └─ Public EC2 (t4g.micro, ARM64)          |
  |  - OTel + Grafana Alloy       |    |      - Linux NAT (ip_forward + MASQUERADE)  |
  |  - API, PostgreSQL(pgvector)  |    |      - Nginx Reverse Proxy (80/443 only)    |
  |    + WAL-G, Redis,            |    |      - SSH 22 완전 차단 (AWS SSM 접속)      |
  |    Kafka(KRaft) / DLQ         |    |                 |                           |
  +---------------+---------------+    |                 v (Internal HTTP/HTTPS)     |
                  |                    |  [Private Subnet 10.0.2.0/24]               |
                  | WAL-G Archive      |   └─ Private EC2 (t4g.medium, ARM64, No EIP)|
                  v                    |      - Single-node k3s + Ingress/cert-mgr   |
  +-------------------------------+    |      - Argo CD + Vault(VSO) + OTel/Alloy    |
  |  Cloudflare R2 (Private)      |--->|      - API + PostgreSQL(WAL-G PITR 복원)    |
  |  - Terraform Remote State     |    |      - 빈 Redis + Kafka(KRaft/PostSync DLQ) |
  |  - PG Base Backup & WAL       |    +---------------------------------------------+
  +-------------------------------+                           |
                  |                                           | Tailnet (WireGuard)
                  +-------------------+-----------------------+
                                      v
  +-------------------------------------------------------------------+
  |  On-Premises Mac Mini (Tailnet)                                   |
  |  - Model Serving                                                  |
  |  - Monitoring Stack: Prometheus, Grafana, Loki, Tempo,            |
  |    Alertmanager (absent() 기반 Primary 장애 감지)                 |
  +-------------------------------------------------------------------+
```

### 설계 원칙 및 제약 조건
- **AWS Managed 서비스 완전 배제:** `RDS`, `EKS`, `ALB`, `NAT Gateway`, `S3`, `Route 53`, `CloudFront`, `ACM`, `Secrets Manager` 미사용.
- **ARM64 통일:** OCI Ampere 및 AWS Graviton (`t4g.micro`, `t4g.medium`) 기반, 모든 k3s 워크로드에 메모리 `requests`/`limits` 명시.
- **Elasticsearch(Nori) 제외:** 현재 아키텍처 범위에서 제외.
- **Zero-SSH Public Exposure:** AWS Public/Private EC2 모두 Security Group 및 NACL에서 TCP 22번 포트 차단, **AWS SSM Session Manager**로 접속.
- **과금 방어:** AWS Cold DR은 평소 `terraform destroy` 상태 유지 + **AWS Budgets 월 $1 알림** 설정.
- **GitOps 보안 분리:** `.github/CODEOWNERS`로 `terraform/`, `ansible/` 경로 보호, Argo CD `root-app.yaml`은 `helm/` 하위 경로만 감시.

## 2. Cold DR 목표 (RTO / RPO)

| 지표 | 목표치 | 달성 메커니즘 |
| --- | --- | --- |
| **RPO** (목표 복구 시점) | **5분 이내** | PostgreSQL `archive_mode=on` + WAL-G 연속 WAL 아카이빙 (`archive_timeout=300s`) -> Cloudflare R2 |
| **RTO** (목표 복구 시간) | **30분 이내** | `terraform apply` (3~5m) -> Ansible 부트스트랩 (7~10m) -> Vault Unseal & Argo CD Sync (5m) -> WAL-G PITR 복원 (5m) -> Cloudflare DNS 전환 (2~5m) |

> Redis는 캐시 용도로 DR 시 빈 인스턴스로 기동하며, Kafka 토픽 및 DLQ는 Argo CD `PostSync` Hook Job으로 선언적 재생성합니다.

## 3. Private EC2 (`t4g.medium`, 4 GiB RAM) 메모리 예산 가이드

| 계층 | 컴포넌트 | Memory Request | Memory Limit |
| --- | --- | ---: | ---: |
| 서비스 | API Server | 256Mi | 512Mi |
| 서비스 | PostgreSQL (pgvector + WAL-G) | 384Mi | 768Mi |
| 서비스 | Redis (Cache) | 64Mi | 128Mi |
| 서비스 | Kafka (KRaft Single-Node) | 384Mi | 640Mi |
| 플랫폼 | Argo CD (Core + Server + Repo + Redis) | 416Mi | 832Mi |
| 플랫폼 | Vault (Standalone) + VSO | 192Mi | 384Mi |
| 플랫폼 | OTel Collector + Grafana Alloy | 192Mi | 384Mi |
| 플랫폼 | cert-manager | 160Mi | 320Mi |
| **합계** | *(k3s + OS 오버헤드 별도 ~500MiB)* | **~2.05 GiB** | **~3.97 GiB** |

## 4. 사전 준비 (`*.example` 파일 작성)

실제 자격증명·계정 ID·IP·도메인은 절대 Git에 커밋하지 않습니다. 아래 예시 파일을 복사하여 로컬에서만 값을 채웁니다 (`.gitignore`에 등록됨):

1. `terraform/aws-dr/backend.hcl.example` -> `terraform/aws-dr/backend.hcl`
2. `terraform/aws-dr/terraform.tfvars.example` -> `terraform/aws-dr/terraform.tfvars`
3. `terraform/oci/backend.hcl.example` -> `terraform/oci/backend.hcl`
4. `terraform/oci/terraform.tfvars.example` -> `terraform/oci/terraform.tfvars`
5. `ansible/inventory/hosts.ini.example` -> `ansible/inventory/hosts.ini`
6. `ansible/inventory/group_vars/all.yml.example` -> `ansible/inventory/group_vars/all.yml`
7. `helm/charts/teumteum/values-secrets.yaml.example` (참고용 — 실제 운영은 Vault + VSO 주입)

## 5. 실행 순서 (Cold DR 모의훈련 기준)

상세 절차는 [Cold DR Failover Runbook](docs/runbooks/cold-dr-failover.md)을 참고하세요.

```bash
# 0. DR 타이머 시작 (RTO 측정)
./scripts/dr-timer.sh start

# 1. AWS Cold DR 인프라 프로비저닝
cd terraform/aws-dr
terraform init -backend-config=backend.hcl
terraform plan -out=dr.tfplan
terraform apply dr.tfplan

# 2. Terraform 출력값으로 Ansible 인벤토리 갱신 후 부트스트랩 실행
cd ../../ansible
ansible-playbook -i inventory/hosts.ini playbooks/site-aws-dr.yml

# 3. Vault 수동 Unseal (docs/runbooks/vault-unseal.md 참고)

# 4. PostgreSQL WAL-G PITR 복원 (Private EC2 내부에서 실행)
# ./scripts/pg-walg-restore.sh

# 5. 헬스체크 검증 및 Cloudflare DNS 레코드 전환 (OCI IP -> AWS Public EC2 IP)
# ./scripts/healthcheck.sh

# 6. DR 모의훈련 종료 후 반드시 AWS 리소스 파기 (과금 방어)
cd ../terraform/aws-dr
terraform destroy
```

## 6. 디렉토리 구조

- `terraform/aws-dr/`: AWS Cold DR 2-Tier VPC, NAT/Nginx EC2, k3s EC2, IAM(SSM/OIDC), Budgets
- `terraform/oci/`: OCI Primary ARM64 VM 기본 스켈레톤
- `ansible/`: OS 하드닝(`common`), NAT+Nginx(`nat-nginx`), k3s+ArgoCD+Tailscale(`k3s-node`)
- `helm/`: Argo CD Root App (`helm/` 경로 제한), `teumteum` 서비스 차트, 플랫폼 설정
- `scripts/`: WAL-G 백업/복원, 헬스체크, DR RTO 계측 스크립트
- `docs/`: Cold DR Failover / Vault Unseal 런북, 장애 회고 템플릿
