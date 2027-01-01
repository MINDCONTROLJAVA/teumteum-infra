# Cold DR Failover Runbook (OCI Primary -> AWS Cold DR)

- **대상 환경:** AWS `ap-northeast-2` 2-Tier VPC (`t4g.micro` NAT/Nginx + `t4g.medium` Private k3s)
- **목표 지표:** RTO 30분 이내 / RPO 5분 이내
- **핵심 제약:** AWS Managed 서비스(`RDS`, `EKS`, `ALB`, `NAT Gateway`, `S3`, `Route 53`, `CloudFront`, `ACM`, `Secrets Manager`) 미사용, SSH 22번 포트 전면 차단(AWS SSM 접속).

---

## 0. 사전 체크리스트

- [ ] 로컬 환경에 `terraform`, `ansible-playbook`, `aws` CLI + `session-manager-plugin` 설치 확인
- [ ] Cloudflare R2 인증 환경변수 (`AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY` for backend) 및 AWS CLI 자격증명 준비
- [ ] Vault Shamir Unseal 키(Threshold 개수 이상) 접근 가능 여부 확인
- [ ] Cloudflare DNS 콘솔/API 접근 준비

---

## 1. 장애 감지 및 DR 선언 (T+0m)

1. 온프레미스 맥미니 모니터링 스택의 **Alertmanager**에서 `absent(up{job="teumteum-node"})` 알람 수신.
2. OCI 콘솔 및 외부 `/healthz` 호출로 Primary VM 장애가 일시적 네트워크 단절이 아닌 실제 불가 상태임을 확인.
3. DR 타이머 시작:
   ```bash
   ./scripts/dr-timer.sh start
   ```

---

## 2. AWS Cold DR 인프라 프로비저닝 (`terraform apply`)

```bash
cd terraform/aws-dr
terraform init -backend-config=backend.hcl
terraform plan -out=dr.tfplan
terraform apply dr.tfplan
```

1. 출력값 확인 (`terraform output`):
   - `public_ec2_instance_id`, `public_ec2_public_ip`
   - `private_ec2_instance_id`, `private_ec2_private_ip`
2. 두 EC2 인스턴스가 AWS SSM Managed Instances에 `Online`으로 등록될 때까지 대기(약 1~2분):
   ```bash
   aws ssm describe-instance-information --region ap-northeast-2 \
     --query "InstanceInformationList[*].[InstanceId,PingStatus]" --output table
   ```
3. 단계 계측:
   ```bash
   cd ../..
   ./scripts/dr-timer.sh lap "terraform-apply"
   ```

---

## 3. Ansible 부트스트랩 (Public NAT/Nginx -> Private k3s)

1. `ansible/inventory/hosts.ini`에 방금 생성된 Instance ID와 `k3s_upstream_ip`(`private_ec2_private_ip`) 반영.
2. Playbook 순차 실행:
   ```bash
   cd ansible
   ansible-playbook -i inventory/hosts.ini playbooks/site-aws-dr.yml
   ```
3. Public EC2 NAT 및 Nginx 동작 확인(SSM 세션 또는 로컬에서 `http://<public_ec2_public_ip>/nginx-healthz` 확인).
4. 단계 계측:
   ```bash
   cd ..
   ./scripts/dr-timer.sh lap "ansible-bootstrap"
   ```

---

## 4. Vault 수동 Unseal 및 VSO 시크릿 동기화

AWS Managed KMS/Secrets Manager를 사용하지 않으므로 Shamir 키로 Vault를 수동 Unseal합니다.
상세 명령은 [Vault Unseal Runbook](vault-unseal.md)을 따릅니다.

1. Private EC2 SSM 접속:
   ```bash
   aws ssm start-session --region ap-northeast-2 --target <private_ec2_instance_id>
   ```
2. Vault Unseal 완료 후 `VaultStaticSecret`이 `teumteum-api-secrets`, `teumteum-pg-walg-secrets`를 정상 생성했는지 확인:
   ```bash
   k3s kubectl -n teumteum get secret teumteum-api-secrets teumteum-pg-walg-secrets
   ```
3. Argo CD가 `teumteum` 서비스(API, PostgreSQL, 빈 Redis, Kafka KRaft + PostSync 토픽/DLQ Job)를 Sync 완료했는지 확인.
4. 단계 계측:
   ```bash
   ./scripts/dr-timer.sh lap "vault-and-argocd"
   ```

---

## 5. PostgreSQL WAL-G PITR 복원 (Cloudflare R2)

Private EC2 SSM 세션 내부에서 실행합니다:

```bash
# 최신 시점(LATEST) 복원
sudo /usr/local/bin/teumteum/pg-walg-restore.sh --confirm

# 특정 시점(PITR) 지정 복원이 필요한 경우
# sudo TARGET_TIME="2027-01-01 12:00:00+09" /usr/local/bin/teumteum/pg-walg-restore.sh --confirm
```

1. PostgreSQL 접속 후 최신 테이블/레코드 및 `pgvector` 확장 상태 검증.
2. Kafka PostSync Job 완료 및 토픽/DLQ 생성 확인:
   ```bash
   k3s kubectl -n teumteum get jobs
   ```
3. 단계 계측:
   ```bash
   ./scripts/dr-timer.sh lap "pg-walg-pitr"
   ```

---

## 6. 헬스체크 검증 및 Cloudflare DNS 전환

1. Private EC2에서 로컬 헬스체크 실행:
   ```bash
   sudo /usr/local/bin/teumteum/healthcheck.sh
   ```
2. 외부에서 Host 헤더를 지정해 AWS Public EC2 경유 응답 검증:
   ```bash
   curl -i -H "Host: api.example.com" http://<public_ec2_public_ip>/healthz
   ```
3. **Cloudflare DNS**에서 서비스 A 레코드를 `OCI Public IP` -> `AWS Public EC2 IP`로 변경 (TTL 짧게 유지 권장).
4. HTTPS 인증서(`cert-manager` Let's Encrypt) 및 실제 도메인 응답 확인:
   ```bash
   curl -fsS https://api.example.com/healthz
   ```
5. 맥미니 Grafana/Prometheus에서 DR 클러스터 메트릭 유입 및 Alertmanager 해제 확인.
6. 타이머 종료:
   ```bash
   ./scripts/dr-timer.sh lap "dns-failover"
   ./scripts/dr-timer.sh stop
   ```

---

## 7. DR 모의훈련 종료 및 리소스 파기 (`terraform destroy`)

> **필수 과금 방어 절차:** 모의훈련이 끝나면 즉시 DNS를 OCI Primary로 원복하고 AWS Cold DR 리소스를 완전히 파기해야 합니다.

1. Cloudflare DNS 레코드를 OCI Primary IP로 원복 후 정상 트래픽 확인.
2. AWS Cold DR 전체 파기:
   ```bash
   cd terraform/aws-dr
   terraform destroy
   ```
3. AWS 콘솔/CLI에서 잔여 EC2, EBS 볼륨, EIP, VPC가 없음을 확인:
   ```bash
   aws ec2 describe-instances --region ap-northeast-2 \
     --filters "Name=tag:Role,Values=cold-dr" "Name=instance-state-name,Values=pending,running,stopping,stopped" \
     --query "Reservations[*].Instances[*].[InstanceId,State.Name]" --output table
   ```
4. [Postmortem Template](../postmortem-template.md)에 단계별 RTO/RPO 측정 결과 및 개선사항 기록.
