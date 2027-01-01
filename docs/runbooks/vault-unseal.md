# Vault Manual Unseal Runbook (Shamir Secret Sharing)

이 프로젝트는 **AWS Managed KMS 및 Secrets Manager를 사용하지 않으므로**, HashiCorp Vault는 기본 Shamir Secret Sharing 방식으로 봉인(Sealed) 상태에서 시작하며 운영자가 수동으로 Unseal해야 합니다.

---

## 1. 보안 원칙

- Unseal Key 및 Root Token은 **절대 Git 저장소, Terraform 변수, Ansible 인벤토리에 저장하지 않습니다.**
- 키는 최소 2개 이상의 오프라인/개인 비밀번호 관리자(예: 1Password, Bitwarden, 로컬 암호화 볼트)에 분산 보관합니다.
- 권장 파라미터: `key-shares=5`, `key-threshold=3` (실습 초기에는 `key-shares=3`, `key-threshold=2`도 가능).

---

## 2. Private EC2 접속 (AWS SSM Session Manager)

SSH 22번 포트가 차단되어 있으므로 SSM으로 접속합니다:

```bash
aws ssm start-session --region ap-northeast-2 --target <private_ec2_instance_id>
```

Vault Pod 상태 확인:

```bash
k3s kubectl -n vault get pods
k3s kubectl -n vault exec -it vault-0 -- vault status
```

---

## 3. 최초 초기화 (최초 1회 / 신규 Cold DR 클러스터 기동 시)

`Initialized: false`인 경우에만 실행합니다:

```bash
k3s kubectl -n vault exec -it vault-0 -- \
  vault operator init -key-shares=3 -key-threshold=2
```

> 출력된 Unseal Key 3개와 Initial Root Token을 즉시 안전한 비밀번호 관리자에 저장하고 터미널 히스토리를 남기지 마세요.

---

## 4. 수동 Unseal 절차 (재기동 또는 Cold DR 복구 시)

Threshold 횟수만큼 서로 다른 Unseal Key를 입력합니다 (키가 명령줄 인자나 쉘 히스토리에 남지 않도록 대화형 입력 사용):

```bash
# Unseal Key #1 입력
k3s kubectl -n vault exec -it vault-0 -- vault operator unseal

# Unseal Key #2 입력 (threshold=2 기준 여기서 Unsealed 완료)
k3s kubectl -n vault exec -it vault-0 -- vault operator unseal
```

상태 확인 (`Sealed: false` 확인):

```bash
k3s kubectl -n vault exec -it vault-0 -- vault status
```

---

## 5. VSO (Vault Secrets Operator) 연동 확인

Cold DR 신규 Vault 인스턴스인 경우 KV v2 시크릿(`secret/teumteum/api`, `secret/teumteum/pg-walg`)과 Kubernetes Auth Role(`teumteum-vso`)을 복원한 뒤 VSO 동기화를 확인합니다:

```bash
k3s kubectl -n teumteum get vaultstaticsecret
k3s kubectl -n teumteum get secret teumteum-api-secrets teumteum-pg-walg-secrets
```

동기화 실패 시 VSO 컨트롤러 로그 확인:

```bash
k3s kubectl -n vault logs -l app.kubernetes.io/name=vault-secrets-operator --tail=100
```
