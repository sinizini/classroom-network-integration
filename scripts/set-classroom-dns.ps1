# =====================================================================
# 교실 PC DNS 자동 변경 스크립트
# - 실제로 인터넷과 통신 중인 어댑터를 스스로 찾아서 그 어댑터의 DNS만 변경합니다.
# - 관리자 권한(Run as Administrator)으로 실행해야 합니다.
# =====================================================================

# 우리가 사용할 DNS 서버 주소 (DMZ 서버)
$targetDns = "192.168.100.100"

# 확인용으로 nslookup 해볼 우리 도메인 목록
$testDomains = @("dns.yangju.kr", "info.yangju.kr", "work.yangju.kr")

Write-Host "===================================" -ForegroundColor Cyan
Write-Host " 교실 DNS 자동 설정 스크립트 시작" -ForegroundColor Cyan
Write-Host "===================================" -ForegroundColor Cyan

# ---------------------------------------------------------------
# 1단계: 관리자 권한으로 실행 중인지 확인
# (관리자 권한이 없으면 DNS 변경이 실패하므로, 미리 확인하고 안내)
# ---------------------------------------------------------------
$currentUser = [Security.Principal.WindowsIdentity]::GetCurrent()
$isAdmin = (New-Object Security.Principal.WindowsPrincipal($currentUser)).IsInRole(
    [Security.Principal.WindowsBuiltInRole]::Administrator
)

if (-not $isAdmin) {
    Write-Host "`n[오류] 이 스크립트는 관리자 권한으로 실행해야 합니다." -ForegroundColor Red
    Write-Host "PowerShell을 마우스 우클릭 -> '관리자 권한으로 실행' 후 다시 시도해주세요." -ForegroundColor Yellow
    exit 1
}

Write-Host "`n[1/4] 관리자 권한 확인 완료" -ForegroundColor Green

# ---------------------------------------------------------------
# 2단계: 실제로 인터넷과 통신 중인 어댑터(물리 어댑터) 자동 탐지
# - 0.0.0.0/0 (모든 목적지) 로 나가는 경로 중, 우선순위(RouteMetric)가
#   가장 낮은(=가장 먼저 쓰이는) 것을 찾음
# - VMware, VirtualBox 같은 가상 어댑터는 이름으로 걸러서 제외
# ---------------------------------------------------------------
Write-Host "`n[2/4] 실제 사용 중인 네트워크 어댑터 탐색 중..."

$activeRoute = Get-NetRoute -DestinationPrefix "0.0.0.0/0" -ErrorAction SilentlyContinue |
    Where-Object { $_.NextHop -ne "0.0.0.0" } |
    Sort-Object RouteMetric |
    Select-Object -First 1

if (-not $activeRoute) {
    Write-Host "[오류] 인터넷으로 나가는 경로를 찾을 수 없습니다. 네트워크 연결을 확인하세요." -ForegroundColor Red
    exit 1
}

$ifIndex = $activeRoute.ifIndex
$adapter = Get-NetAdapter -ifIndex $ifIndex

# 가상 어댑터 이름 패턴 (필요 시 목록 추가 가능)
$virtualPatterns = @("VMware", "VirtualBox", "Hyper-V", "Loopback")
$isVirtual = $false
foreach ($pattern in $virtualPatterns) {
    if ($adapter.InterfaceDescription -match $pattern) {
        $isVirtual = $true
    }
}

if ($isVirtual) {
    Write-Host "[경고] 감지된 어댑터($($adapter.Name))가 가상 어댑터로 보입니다." -ForegroundColor Yellow
    Write-Host "실제 물리 어댑터인지 한 번 더 확인이 필요합니다. 관리자에게 문의하세요." -ForegroundColor Yellow
    exit 1
}

Write-Host "  -> 감지된 어댑터: $($adapter.Name) (ifIndex: $ifIndex)" -ForegroundColor Green
Write-Host "  -> 종류: $($adapter.InterfaceDescription)"

# ---------------------------------------------------------------
# 3단계: 기존 DNS 값 백업 (기록만, 파일로 저장 -> 원상복구용)
# ---------------------------------------------------------------
Write-Host "`n[3/4] 기존 DNS 설정 백업 중..."

$backupPath = "$env:USERPROFILE\dns_backup_before_change.txt"
$oldDns = Get-DnsClientServerAddress -InterfaceIndex $ifIndex -AddressFamily IPv4
$oldDns | Out-File -FilePath $backupPath -Encoding UTF8

Write-Host "  -> 기존 DNS: $($oldDns.ServerAddresses -join ', ')"
Write-Host "  -> 백업 위치: $backupPath" -ForegroundColor Green

# ---------------------------------------------------------------
# 4단계: DNS 변경 및 검증
# ---------------------------------------------------------------
Write-Host "`n[4/4] DNS를 $targetDns 로 변경합니다..."

try {
    Set-DnsClientServerAddress -InterfaceIndex $ifIndex -ServerAddresses $targetDns
}
catch {
    Write-Host "[오류] DNS 변경 실패: $_" -ForegroundColor Red
    exit 1
}

# DNS 캐시 초기화 (이전 캐시된 결과가 남아있으면 테스트가 부정확할 수 있음)
Clear-DnsClientCache

Start-Sleep -Seconds 1

# 변경 확인
$newDns = Get-DnsClientServerAddress -InterfaceIndex $ifIndex -AddressFamily IPv4
Write-Host "  -> 변경 후 DNS: $($newDns.ServerAddresses -join ', ')" -ForegroundColor Green

# ---------------------------------------------------------------
# 최종 확인: 우리 도메인들이 정상적으로 조회되는지 테스트
# ---------------------------------------------------------------
Write-Host "`n===================================" -ForegroundColor Cyan
Write-Host " 도메인 조회 테스트" -ForegroundColor Cyan
Write-Host "===================================" -ForegroundColor Cyan

$allSuccess = $true

foreach ($domain in $testDomains) {
    try {
        $result = Resolve-DnsName -Name $domain -Server $targetDns -ErrorAction Stop
        $ip = ($result | Where-Object { $_.Type -eq "A" } | Select-Object -First 1).IPAddress
        if ($ip -eq $targetDns) {
            Write-Host "  [성공] $domain -> $ip" -ForegroundColor Green
        }
        else {
            Write-Host "  [주의] $domain -> $ip (예상과 다름)" -ForegroundColor Yellow
            $allSuccess = $false
        }
    }
    catch {
        Write-Host "  [실패] $domain 조회 불가: $_" -ForegroundColor Red
        $allSuccess = $false
    }
}

Write-Host "`n===================================" -ForegroundColor Cyan
if ($allSuccess) {
    Write-Host " 전체 완료: 모든 도메인이 정상 조회됩니다." -ForegroundColor Green
}
else {
    Write-Host " 일부 실패: 위 결과를 확인해주세요." -ForegroundColor Yellow
    Write-Host " (DMZ 서버 연결 상태, 방화벽, 네트워크 연결을 확인하세요)"
}
Write-Host "===================================" -ForegroundColor Cyan
