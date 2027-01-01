# AGENTS.md

`teumteum-infra` 저장소에서 일하는 AI 코딩 도구와 사람이 함께 따르는 규칙입니다.

## 저장소 역할

`teumteum` 프로젝트의 멀티클라우드 인프라(OCI Primary + AWS Cold DR) 코드와 GitOps 매니페스트를 관리합니다.

| 경로 | 내용 | 비고 |
| --- | --- | --- |
| `terraform/aws-dr/` | AWS Cold DR 2-Tier VPC, NAT/Nginx, k3s, IAM, Budgets | 평소 `terraform destroy` 유지 |
| `terraform/oci/` | OCI Primary ARM64 VM 골격 | 기존 리소스 import 또는 관리 |
| `ansible/` | OS 하드닝(`common`), NAT/Nginx(`nat-nginx`), k3s(`k3s-node`) | AWS는 SSM 접속 (SSH 22 차단) |
| `helm/` | Argo CD Root App, `teumteum` 서비스 차트, 플랫폼 values | Argo CD 감시 범위 (`helm/` 전용) |
| `scripts/` | WAL-G 백업/복원, 헬스체크, DR RTO 계측 | `bash -n` 검증 대상 |
| `docs/` | Cold DR Failover / Vault Unseal 런북, 회고 템플릿 | 운영·훈련 절차 문서 |

## 절대 하지 않는 것

- **비밀 값·계정 식별자를 커밋하지 않는다.** API 키, R2/AWS/OCI 자격증명, 비밀번호, 실제 계정 ID, 실제 공인 IP, 개인 이메일은 `*.example` 파일에만 플레이스홀더로 남기고 실제 값은 로컬(gitignored) 또는 Vault에만 둔다.
- **AWS Managed 서비스를 추가하지 않는다.** `RDS`, `EKS`, `ALB`, `NAT Gateway`, `S3`, `Route 53`, `CloudFront`, `ACM`, `Secrets Manager`는 사용하지 않는다.
- **SSH 22번 포트를 AWS Security Group이나 NACL에 열지 않는다.** EC2 접속은 AWS SSM Session Manager만 사용한다.
- **사용자 승인 없이 원격 인프라를 변경하지 않는다.** `terraform apply`, `terraform destroy`, `ansible-playbook`, `kubectl apply` 등 실제 클라우드/클러스터 상태를 바꾸는 명령은 명시적 요청이 있을 때만 실행한다.
- **`.gitignore`의 시크릿·상태 파일 제외 항목을 지우거나 우회하지 않는다.**
- **`main`에 직접 푸시하지 않는다.** 변경은 작업 브랜치와 PR로 진행한다.

## 아키텍처 및 코드 원칙

- **ARM64 통일:** 모든 EC2 AMI/인스턴스 타입(`t4g.*`), 컨테이너 이미지, `nodeSelector`(`kubernetes.io/arch: arm64`)는 ARM64를 기준으로 유지한다.
- **메모리 상한 필수:** `helm/` 아래의 모든 워크로드에는 `resources.requests.memory`와 `resources.limits.memory`를 반드시 명시한다(`t4g.medium` 4 GiB RAM 예산 준수).
- **과도한 추상화 금지:** `terraform/aws-dr/`, `terraform/oci/`는 직접 수정·실습하기 쉽도록 읽기 쉬운 평탄한 구조를 유지한다.

## Git·Jira 자동화 규칙

`MINDCONTROLJAVA` 조직의 **GitHub for Jira** 앱과 Jira Automation(`hyeju.atlassian.net`, `SCRUM` 프로젝트)이 이 저장소에도 연결되어 있습니다.

1. Jira에서 작업 번호를 확인한다. 예: `SCRUM-14`
2. 작업 브랜치를 만들어 원격에 푸시한다 → **Jira 이슈가 자동으로 `진행 중`으로 전환**된다.
3. 커밋·푸시 후 PR을 올린다.
4. 리뷰·CI 통과 후 PR을 병합한다 → **Jira 이슈가 자동으로 `완료`로 전환**된다.

> **주의:** 아직 완료 기준(실제 배포·동작 검증 등)을 충족하지 않은 중간 PR이라면, 해당 `SCRUM-번호`가 PR 병합과 동시에 `완료`로 바뀔 수 있으므로 작업 단위(이슈 쪼개기)를 맞춰 사용하거나 병합 후 Jira 상태를 확인한다.

### 이름 짓는 법

| 무엇 | 형식 | 예 |
| --- | --- | --- |
| 브랜치 | `종류/SCRUM-번호-짧은-설명` | `feat/SCRUM-14-oci-pgvector` |
| 커밋 | `종류: 한 일` | `chore: OCI k3s 플레이북 변수 정리` |
| PR 제목 | `종류: 한 일 (SCRUM-번호)` | `feat: OCI PostgreSQL pgvector 설정 추가 (SCRUM-14)` |

- 종류: `feat`, `fix`, `docs`, `chore`
- 브랜치 설명은 영어 소문자와 `-`만 사용한다. 커밋 메시지와 PR 제목·본문은 한국어로 쓴다.
- 병합은 `Merge`를 기본으로 한다(스택 PR에는 `Squash` 금지).

## PR 전 정적 검증

PR을 올리기 전에 로컬에서 가능한 정적 검증을 실행한다:

```bash
terraform fmt -check -recursive terraform/
helm lint helm/charts/teumteum
helm template teumteum helm/charts/teumteum > /dev/null
bash -n scripts/*.sh
```
