# 🌐 내가 만든 웹사이트를 인터넷에 올려 누구나 쓰게 하기

> AWS 서울 리전에 VPC부터 직접 구성하고, 직접 만든 포트폴리오 사이트를 EC2의 Nginx로 배포한 실습입니다.

<br>

## 1. 외부 접속 검증

| 항목 | 내용 |
| --- | --- |
| 선택한 방식 | **(A) 브라우저로 `http://<퍼블릭IP>` 접속** (추가로 `/health`도 확인) |
| 접속 주소 | `http://43.202.2.43` |
| 확인한 시각 | 2026-12-23 03:24 (한국 시각) |
| 결과 | 포트폴리오 페이지가 정상 표시됨. `/health`는 `200 OK`와 `OK` 응답 |

<br>

실습이 끝난 후 서버를 삭제하였으므로, 현재는 접속이 불가능한 상태입니다. <br>
아래 화면은 보너스 과제까지 모두 마친 상태에서 캡처한 결과입니다. <br>
Nginx를 직접 설치했을 때의 응답은 [실행 기록](docs/run-log.md)에 있습니다. <br><br>

![브라우저 접속 결과](docs/images/web.png)

<br>

![헬스체크 결과](docs/images/health.png)

<br>
<br>

## 2. 아키텍처

![아키텍처 다이어그램](docs/architecture.png)

<br>

| 구성 요소 | 설정 | 역할 |
| --- | --- | --- |
| VPC | `10.0.0.0/16` | AWS 안에 만든 나만의 네트워크 |
| Public Subnet | `10.0.1.0/24`, 퍼블릭 IP 자동 할당 | VPC를 나눈 구역. 서버를 배치하는 곳 |
| Internet Gateway | VPC에 연결 | VPC와 인터넷이 통신하는 출입구 |
| Route Table | `0.0.0.0/0 → Internet Gateway` | 목적지에 따라 트래픽을 보낼 곳을 정하는 표 |
| Security Group | 80과 443(보너스)은 전체, 22는 내 IP만 허용 | 서버로 들어오는 트래픽을 검사하는 방화벽 |
| EC2 | `t3.micro`, Ubuntu 26.04 LTS, gp3 8GiB | Nginx를 실행하는 서버 (보너스에서 Docker 컨테이너로 변경) |

<br>
<br>

## 3. 파일 안내

| 파일 | 내용 |
| --- | --- |
| [docs/architecture.png](docs/architecture.png) | 아키텍처 다이어그램 |
| [docs/run-log.md](docs/run-log.md) | 구성과 배포 명령의 출력 기록 |
| [docs/troubleshooting.md](docs/troubleshooting.md) | 트러블슈팅 보고서 |
| [docs/cleanup-checklist.md](docs/cleanup-checklist.md) | 리소스 정리 체크리스트 |
| [infra/iam-policy.json](infra/iam-policy.json) | 실습용 IAM 사용자의 최소 권한 정책 |
| [infra/infra.sh](infra/infra.sh) | 인프라 생성, 조회, 삭제 스크립트 |
| [server/](server) | Nginx, Docker, HTTPS 설정 |
| [site/](site) | 배포한 웹사이트 |

<br>

## 4. 실행 방법

```bash
# AWS CloudShell: 네트워크와 서버 생성
bash infra.sh create <내 공인 IP> "<SSH 공개 키>"

# 서버: Nginx 설치와 사이트 배포
sudo bash ~/app/server/setup-nginx.sh

# AWS CloudShell: 모두 삭제
bash infra.sh delete
```

<br>

## 5. IAM 최소 권한

`AdministratorAccess`나 `AmazonEC2FullAccess` 대신 [직접 작성한 정책](infra/iam-policy.json)을 사용했습니다. <br>
CloudShell을 사용하기 위해 `AWSCloudShellFullAccess`를 함께 연결했습니다. <br>

| 제한 | 방법 |
| --- | --- |
| 서울 리전에서만 작업 | `aws:RequestedRegion`과 리소스 ARN의 리전 |
| `t3.micro`만 생성 | `ec2:InstanceType` |
| 이 실습의 자원만 삭제하고 방화벽 규칙을 변경 | `aws:ResourceTag/Project = web-deploy` |
| 다른 자원에 태그를 붙여 위 제한을 우회하는 것을 방지 | `ec2:CreateAction` (자원을 만들 때만 태그 허용) |
| S3, RDS 등 다른 서비스 사용 불가 | 허용 목록에 없음 |

<br>

## 6. 과제 목표

### ⑴ VPC, Subnet, Route Table, Internet Gateway의 역할과 트래픽 흐름

VPC는 AWS 안에 만든 독립된 네트워크이고, 서브넷은 그 네트워크를 나눈 구역입니다. <br>
Internet Gateway는 VPC와 인터넷을 연결하고, Route Table은 트래픽을 어디로 보낼지 정합니다. <br>
퍼블릭 서브넷은 특별한 종류의 서브넷이 아닙니다. <br>
연결된 Route Table에 `0.0.0.0/0 → Internet Gateway` 경로가 있으면 퍼블릭 서브넷이 됩니다. <br>

- 들어오는 요청 : 사용자 → Internet Gateway → 서브넷 → Security Group → EC2의 Nginx
- 나가는 응답 : Nginx → Route Table에서 `0.0.0.0/0` 경로 확인 → Internet Gateway → 사용자

<br><br>

이를 회사 건물에 비유하면 다음과 같습니다. <br>
방문자는 정문으로 들어와 직원을 만나고, 직원의 답변도 정문을 거쳐 방문자에게 돌아갑니다. <br>
인터넷에서 접속할 수 있는 방이 퍼블릭 서브넷이고, 접속할 수 없는 방이 프라이빗 서브넷입니다. <br><br>


![회사 건물에 비유한 VPC](docs/images/vpc-building.png)

- **VPC** : 회사 건물
- **Subnet** : 건물 안의 방
- **Internet Gateway** : 건물의 정문
- **Route Table** : 어디로 갈지 정해 둔 경로
- **EC2** : 방에서 일하는 직원

<br>
<br>

### ⑵ Security Group과 IAM의 차이, 최소 권한 원칙

| 구분 | Security Group | IAM |
| --- | --- | --- |
| 통제 대상 | 서버로 오가는 네트워크 트래픽 | AWS 자원을 다루는 작업(API 호출) |
| 판단 기준 | IP 주소, 프로토콜, 포트 | 사용자, 작업, 리소스, 조건 |
| 예시 | 22번 포트는 내 IP만 접속 가능 | 이 사용자는 `t3.micro`만 생성 가능 |
| 막혔을 때 증상 | 응답이 없어 시간 초과 | `UnauthorizedOperation`, `AccessDenied` 메시지 |

두 설정은 서로를 대신하지 않습니다. <br>
IAM 권한이 있어도 Security Group이 막으면 SSH로 접속할 수 없고, SSH로 접속할 수 있어도 IAM 권한이 없으면 서버를 삭제할 수 없습니다. <br>
최소 권한을 적용하는 이유는 계정이 유출되거나 실수를 했을 때 피해 범위를 줄이기 위해서입니다. <br>
필요한 작업만 허용하고, 리전과 유형과 태그로 범위를 더 좁혔습니다.


<br><br>

이를 회사 건물에 비유하면 다음과 같습니다.

- **Security Group** : 사무실 문 앞의 경비원. 누가 들어올 수 있는지 확인합니다.
- **IAM** : 직원의 업무 권한. 무슨 일을 해도 되는지 정합니다.
- **최소 권한 원칙** : 맡은 일에 필요한 권한만 주는 것. 청소 담당자에게 금고 열쇠까지 주지 않는 것과 같습니다.

<br>

이번 실습에서는 <br>
80번 포트를 닫았을 때는 Security Group이 막아 시간 초과가 발생했고, <br>
허용하지 않은 `t3.small` 서버를 만들려고 했을 때는 IAM이 막아 권한 오류가 발생했습니다.

<br>
<br>

### ⑶ 외부 요청이 EC2의 웹 서버까지 도달하는 데 필요한 설정

아래 조건 중 하나라도 빠지면 접속할 수 없습니다.

① **퍼블릭 IP** : 인터넷에서 서버를 찾을 수 있는 주소가 있어야 합니다. <br>
② **Internet Gateway** : VPC에 연결되어 있어야 합니다. <br>
③ **라우팅** : 서브넷의 Route Table에 `0.0.0.0/0 → Internet Gateway` 경로가 있어야 응답이 돌아갈 수 있습니다. <br>
④ **Security Group** : 인바운드 80번 포트가 `0.0.0.0/0`에 열려 있어야 합니다. 상태를 기억하는 방화벽이므로 응답은 따로 허용하지 않아도 됩니다. <br>
⑤ **웹 서버** : Nginx가 실행 중이고 80번 포트에서 요청을 기다려야 합니다. <br>

서브넷 단위 방화벽인 네트워크 ACL도 경로에 있지만, 기본값이 모두 허용이라 변경하지 않았습니다.

<br>
<br>

### ⑷ 로그와 증상을 근거로 원인을 찾는 과정

증상만 보아도 문제를 확인할 구간을 좁힐 수 있습니다.

| 증상 | 먼저 의심할 곳 |
| --- | --- |
| 시간 초과 (`timed out`) | Security Group, 라우팅, 퍼블릭 IP |
| 연결 거부 (`Connection refused`) | 서버까지는 도달했으나 웹 서버가 꺼져 있음 |
| `403`, `404`, `500` | Nginx까지 도달했으므로 Nginx 설정이나 파일 |
| `UnauthorizedOperation` | IAM 정책 |

<br>

서버 안에서 `curl http://localhost`를 먼저 실행하면 문제가 서버 안에 있는지 밖에 있는지 구분할 수 있습니다. <br>
실제 과정은 [트러블슈팅 보고서](docs/troubleshooting.md)에 기록했습니다.

<br>
<br>

### ⑸ 과금 요인과 안전한 정리 순서

| 자원 | 과금 기준 (서울 리전, 2026-12-23 확인, 세금 제외) | 서버를 중지하면 |
| --- | --- | --- |
| EC2 `t3.micro` | 실행 시간, 시간당 $0.013 | 멈춤 |
| EBS gp3 | 볼륨 크기와 보관 기간, GB당 월 $0.0912 | **계속 발생** |
| 퍼블릭 IPv4 (Elastic IP 포함) | 할당 시간, 시간당 $0.005 | 자동 할당 주소는 멈춤, **Elastic IP는 계속 발생** |
| NAT Gateway, ELB, RDS | 만들어 둔 시간 (이번 실습에서는 만들지 않음) | 해당 없음 |

VPC, 서브넷, Route Table, Internet Gateway, Security Group은 무료입니다.

자원 정리는 **EC2 → 키페어와 Security Group → 서브넷과 Route Table → Internet Gateway → VPC** 순으로 실시했습니다. <br>
과금되는 자원과 다른 자원에 의존하는 자원부터 최우선으로 삭제했습니다. <br>
다른 자원이 사용 중인 것은 삭제할 수 없기 때문입니다.

<br>
<br>

### ⑹ `0.0.0.0/0`으로 열 때의 위험과 대안

`0.0.0.0/0`은 전 세계 모든 IP를 뜻합니다. <br>
웹사이트의 80번과 443번은 누구나 접속해야 하므로 열었지만, 관리용인 22번까지 열면 위험합니다.

<br>

| 포트 | 모두에게 열었을 때의 위험 | 이번 실습의 설정 |
| --- | --- | --- |
| 22 (SSH) | 자동화된 로그인 시도가 계속 들어오고, 키가 유출되면 누구나 서버를 조작할 수 있음 | 내 IP `/32`만 허용 |
| 80, 443 (웹) | 웹 서버의 취약점을 노린 요청이나 대량 요청이 서버에 직접 도달함 | 공개 서비스이므로 전체 허용 |

<br>

서버를 인터넷에 직접 공개하지 않는 방법은 다음과 같습니다.

| 방법 | 접속 경로 | 장점 | 단점 | 적합한 경우 |
| --- | --- | --- | --- | --- |
| 내 IP만 허용 | 내 컴퓨터 → EC2 | 간단하고 추가 비용이 없음 | IP가 바뀌면 규칙을 수정해야 함 | 혼자 하는 실습 |
| VPN | 관리자 → VPN → EC2 | 22번을 인터넷에 열지 않아도 됨 | VPN 구축과 운영 비용 | 여러 명이 서버를 관리할 때 |
| ALB | 방문자 → ALB → EC2 | ALB만 공개하고, EC2는 ALB에서 온 요청만 허용 | ALB 비용 | 실제 웹 서비스를 운영할 때 |

VPN은 **관리자 접속**, ALB는 **방문자의 웹 접속**을 위한 방법이므로 함께 사용할 수 있습니다. <br>
이번 실습에서는 혼자 짧게 사용하는 서버라서 내 IP만 허용하는 방법을 선택했습니다.

<br>
<br>

### ⑺ IAM 권한을 점진적으로 늘리는 절차

처음부터 넓은 권한을 주지 않고, 필요한 사항이 확인될 때마다 해당 권한을 하나씩 추가합니다.

| 순서 | 할 일 | 확인할 근거 |
| --- | --- | --- |
| ① | 꼭 필요한 작업만 허용하고 시작 | 실습에서 실행할 명령 목록 |
| ② | 거부되면 어떤 작업이 막혔는지 확인 | 오류 메시지의 작업 이름, CloudTrail의 `errorCode` |
| ③ | 정말 필요한 작업인지 판단 | 필요 없으면 추가하지 않음 |
| ④ | 그 작업만 추가하고 리전, 유형, 태그로 범위를 제한 | 변경한 정책 내용 |
| ⑤ | 다시 실행해서 필요한 작업은 되고 나머지는 막히는지 확인 | 실행 결과, `--dry-run` |
| ⑥ | 사용하지 않는 권한을 주기적으로 제거 | IAM의 마지막 사용 시각, CloudTrail 기록 |

자세한 과정은 [트러블슈팅 보고서](docs/troubleshooting.md) 2번과 4번에 있습니다.

<br>

**이번 실습에 적용한 예**
- **추가한 권한** : Route Table을 삭제하려면 서브넷과의 연결부터 해제해야 해서 `ec2:DisassociateRouteTable` 하나만 추가했습니다.
- **추가하지 않은 권한** : `t3.small` 생성과 S3 조회는 거부되었지만, 실습에 필요하지 않아 그대로 두었습니다. 

<br>

**감사 로그(CloudTrail) 활용** <br>
CloudTrail은 누가, 언제, 어떤 작업을 했고 성공했는지를 기록합니다. <br>
이벤트 기록에서 사용자 이름으로 검색하면 거부된 작업은 권한을 추가할지 판단하는 근거가 되고, 한 번도 쓰지 않은 작업은 권한을 제거할 근거가 됩니다. <br>
이번 실습에서는 오류 메시지만으로 원인을 알 수 있었으므로, CloudTrail은 별도로 조회하지 않았습니다.



<br>
<br>

### ⑻ 방문자가 늘어날 때의 확장 방법

이번 구성은 서버가 1대라서 방문자가 몰리면 느려지고, 서버가 멈추면 사이트도 멈춥니다. <br>
실제로 적용하지는 않았으며, 만약 확장하는 경우 아래와 같은 순서로 진행할 계획입니다.

**① 병목 분석 : 무엇이 부족한지 먼저 확인**

| 확인할 것 | 병목으로 보는 신호 | 먼저 할 일 |
| --- | --- | --- |
| CPU | 사용률이 계속 높거나 `t3.micro`의 CPU 크레딧이 바닥남 | 더 큰 유형으로 변경하거나 서버 추가 |
| 메모리 | 남은 메모리가 거의 없음 | 메모리가 큰 유형으로 변경 |
| 네트워크 | 전송량이 인스턴스의 한도에 가까움 | 이미지 용량 축소, CDN 사용 |
| 웹 서버 | 응답 시간과 `5xx` 오류가 늘어남 | Nginx 로그와 설정 확인 |

CPU와 네트워크는 CloudWatch에서 바로 볼 수 있고, 메모리는 CloudWatch 에이전트를 설치해야 볼 수 있습니다.

<br>

**② 분산(ALB) : 요청을 여러 서버에 나누기**
- **도입 기준** : 서버 1대로 부족하거나, 1대가 멈춰도 서비스가 계속되어야 할 때
- **구성** : 서로 다른 가용 영역 2곳에 EC2를 1대씩 두고 앞에 ALB를 배치
- **장애 대응** : ALB가 `/health`를 주기적으로 확인하고, 응답하지 않는 서버에는 요청을 보내지 않음

<br>

**③ 자동 확장(Auto Scaling) : 서버 수를 자동으로 조절하기**
- **도입 기준** : 시간대에 따라 방문자 수의 차이가 클 때
- **서버 수** : 최소 2대, 최대 4대
- **조절 기준** : 평균 CPU 사용률 50%를 목표로 설정하면, 넘을 때 서버를 늘리고 여유가 생기면 줄임
- **비용 관리** : 최대 대수를 정해 두어 비용이 한없이 늘어나는 것을 방지

<br>

위의 숫자는 시작할 때 사용할 예시이며, 실제 값은 부하 테스트를 하고 조정해야 합니다. <br>
ALB는 요청을 **나누는** 역할이고, Auto Scaling은 서버 수를 **조절하는** 역할입니다.

<br>
<br>

## 7. 보너스

### ⑴ HTTPS

- 도메인 : `jongkyu.duckdns.org` (DuckDNS 무료 서브도메인)
- 인증서 : Let's Encrypt (`certbot`, webroot 방식)
- 결과 : `https://jongkyu.duckdns.org/health`가 `200 OK`로 응답하고, 도메인의 HTTP 요청은 HTTPS로 이동(301)
- 유효 기간 : 2027-03-22까지, `certbot renew --dry-run`으로 자동 갱신 시험 성공

<br>
<br>

### ⑵ Docker

| 항목 | 내용 |
| --- | --- |
| 이미지 | `web-deploy:1.0` (`nginx:stable-alpine` 기반, [Dockerfile](server/Dockerfile)) |
| 실행 방식 | `docker run -d --name web --restart unless-stopped -p 80:80 web-deploy:1.0` |
| 포트 매핑 | 서버 80 → 컨테이너 80 (HTTPS 적용 후 443 → 443 추가) |
| 인스턴스 내부 `curl http://localhost` | `200 OK` |
| 외부 접속 | `http://43.202.2.43` 정상 표시, `/health`는 `200 OK`와 `OK` 응답 (2026-12-23 03:26 한국 시각) |

<br>

![docker ps 결과](docs/images/docker-ps.png)

<br>

![컨테이너로 바꾼 뒤 외부 접속 결과](docs/images/docker-web.png)

<br>

![HTTPS 접속 결과](docs/images/https.png)
