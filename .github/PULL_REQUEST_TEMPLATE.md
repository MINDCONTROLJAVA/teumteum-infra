## 무엇을 바꿨나

<!-- 바뀐 내용과 이번 PR에서 정한 주요 결정 (Terraform/Ansible/Helm/스크립트 범위) -->

## 왜 바꿨나

<!-- 관련 배경 및 Jira 이슈 맥락 -->

## 어떻게 확인하나

<!-- 정적 검증 결과(terraform fmt, helm lint, bash -n 등) 및 적용/확인 순서 -->
- [ ] `terraform fmt -check -recursive terraform/` 통과
- [ ] `helm lint helm/charts/teumteum` 통과
- [ ] `bash -n scripts/*.sh` 통과
- [ ] 실제 키·비밀번호·계정 ID·실제 IP 등 민감 정보 미포함 확인

## 아직 남은 결정

<!-- 없으면 "없음" -->
