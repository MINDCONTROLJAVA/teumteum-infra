# Incident / Cold DR Drill Postmortem Template

- **제목:** (예: Cold DR 모의훈련 #1 / OCI Primary 장애 대응)
- **일시:** YYYY-MM-DD HH:MM ~ HH:MM KST
- **유형:** [ ] 실제 장애 / [ ] Cold DR 모의훈련
- **작성자:** `<이름>`

---

## 1. 요약 (Executive Summary)

- **발생 배경 / 시나리오:**
- **사용자 영향 범위:** (다운타임, 영향 받은 API/기능)
- **최종 복구 결과:**

---

## 2. RTO / RPO 측정 결과

| 지표 | 목표치 | 실측치 | 달성 여부 | 비고 |
| --- | --- | --- | --- | --- |
| **MTTD** (장애 감지) | 3분 이내 | `MMm SSs` | [ ] Pass / [ ] Fail | Alertmanager `absent()` 감지 시각 기준 |
| **RTO** (서비스 복구) | 30분 이내 | `MMm SSs` | [ ] Pass / [ ] Fail | `./scripts/dr-timer.sh stop` 결과 첨부 |
| **RPO** (데이터 손실) | 5분 이내 | `MMm SSs` | [ ] Pass / [ ] Fail | 복원 후 DB 최신 레코드 시각 vs 장애 시각 |

### 단계별 소요 시간 (`dr-timer.sh` 기준)

| 단계 | 소요 시간 | 병목/이슈 메모 |
| --- | --- | --- |
| 1. `terraform apply` + SSM Online 대기 | | |
| 2. Ansible (`nat-nginx` + `k3s-node`) | | |
| 3. Vault Unseal + Argo CD Sync | | |
| 4. PostgreSQL WAL-G PITR 복원 | | |
| 5. 헬스체크 + Cloudflare DNS 전환 | | |
| **총합 (Total RTO)** | | |

---

## 3. 타임라인 (Timeline, KST)

| 시각 | 이벤트 / 수행 조치 | 담당 / 도구 |
| --- | --- | --- |
| HH:MM | Alertmanager `absent()` 알람 발생 | Mac Mini Monitoring |
| HH:MM | `terraform apply` 실행 | Terraform |
| HH:MM | | |

---

## 4. 원인 분석 (Root Cause / Bottleneck Analysis)

- **직접 원인:**
- **근본 원인 / 설계상 제약:**
- **잘 작동한 점 (What went well):**
- **개선이 필요한 점 (What went poorly):**

---

## 5. 후속 조치 (Action Items)

| 우선순위 | 조치 항목 | 대상 파일/영역 | 목표 기한 | 상태 |
| --- | --- | --- | --- | --- |
| P0 | | | | [ ] Open |
| P1 | | | | [ ] Open |

---

## 6. 비용 정리 확인 (Cold DR 훈련 시 필수)

- [ ] Cloudflare DNS를 OCI Primary로 원복 완료
- [ ] `terraform destroy` 정상 완료 (잔여 EC2/EBS/EIP 0건 확인)
- [ ] AWS Budgets 월 $1 알림 기준 예상 비용 기록: `$0.XX`
