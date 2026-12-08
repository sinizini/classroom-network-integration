# 교실 통합 네트워크 구축 (DNS + 리버스 프록시)

자체 DNS 서버와 리버스 프록시(Nginx Proxy Manager)로, 사설 IP 하나에서 3개 조의 프로젝트를 각자 도메인 이름으로 접속할 수 있게 만든 교실 내부망 인프라 작업입니다.
(클라우드 엔지니어 부트캠프, 2026.08.03~08.04, 2명 담당 · 3개 조 연계)

![흐름도](images/flow.jpg)

```
학생 PC → DNS (192.168.100.100) → NPM (80/443) → 각 프로젝트 컨테이너
```

## 내가 맡은 일

선행 작업자가 구성하던 Docker 기반 Linux 서버를 이어받아 연동을 마무리했습니다.

1. **안전한 작업 준비:** 작업 전 `/home` 전체를 tar로 백업하고 백업 파일 권한을 제한
2. **보안 점검:** 외부에 열려 있던 백엔드 8000, DB 3306 포트를 닫고 Docker 내부 네트워크로만 통신하도록 변경
3. **연결 확인:** `docker network inspect`로 컨테이너 연결을 확인하고, DNS DB를 직접 조회해 3개 도메인의 A레코드 등록 확인
4. **DNS 설정:** 상위 DNS 포워딩(1.1.1.1, 8.8.8.8)을 점검한 뒤 교실 PC DNS 변경
5. **검증:** `nslookup`, `curl`로 DNS → 프록시 → 백엔드까지 단계별 응답 확인
6. **자동화:** 교실 PC마다 하던 DNS 변경을 PowerShell 스크립트로 자동화 → [set-classroom-dns.ps1](scripts/set-classroom-dns.ps1)

## 결과

- 3개 도메인 정상 접속 확인
- 외부 노출 통로를 NPM(80/443) 하나로 일원화
- 교실 PC DNS 설정을 스크립트 한 번 실행으로 적용 (어댑터 자동 탐지, 기존 설정 백업·원복 포함)

## 폴더 구성

```
docs/project_overview.md     전체 구성과 네트워크 구조
docs/work_log_20260803.md    작업 기록 (우선순위별 진행 내용)
scripts/set-classroom-dns.ps1  교실 PC DNS 자동 변경 스크립트
images/flow.jpg              흐름도
```

## 기술

Ubuntu Linux · Docker · Docker Compose · Nginx Proxy Manager · BIND DNS · MariaDB · PowerShell

---

IP 주소와 도메인은 교실 내부망 전용입니다.
