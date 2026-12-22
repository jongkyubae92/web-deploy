# 트러블슈팅 보고서

## 1. 외부에서만 웹사이트에 접속할 수 없음

Security Group의 역할을 확인하려고 80번 포트 규칙을 일부러 제거해 재현한 장애입니다.

| 단계 | 내용 |
| --- | --- |
| 재현 | `bash infra.sh close-http`로 80번 인바운드 규칙 제거 |
| 증상 | 브라우저와 `curl`이 응답을 받지 못하고 시간 초과됨 |
| 가설 | ① Nginx가 꺼졌다 ② Security Group이 80번을 막는다 ③ 라우팅이나 퍼블릭 IP에 문제가 있다 |
| 검증 | 아래의 검증 결과 참고 |
| 조치 | `bash infra.sh open-http`로 80번 규칙을 다시 추가 |
| 결과 | 외부에서 다시 200 응답을 받음 |
| 재발 방지 | 규칙을 바꾼 뒤에는 `infra.sh status`로 인바운드 규칙을 조회하고, 외부에서 `/health`를 호출해 확인 |

### 증상

```console
PS> curl.exe -i --max-time 10 http://43.202.2.43/health
curl: (28) Connection timed out after 10004 milliseconds
```

### 검증

| 가설 | 확인 방법 | 결과 | 판단 |
| --- | --- | --- | --- |
| ① Nginx | 서버 안에서 `systemctl is-active nginx`, `curl http://localhost/health` | `active`, 200 | 원인 아님 |
| ② Security Group | `bash infra.sh status`의 인바운드 규칙 | 22번만 있고 80번이 없음 | **원인** |
| ③ 라우팅, 퍼블릭 IP | SSH 접속이 되는지, Route Table에 `0.0.0.0/0` 경로가 있는지 | 같은 IP로 SSH 접속 성공 | 원인 아님 |

SSH도 같은 퍼블릭 IP와 라우팅을 사용하므로, SSH가 되는데 HTTP만 안 되면 라우팅 문제가 아닙니다.

추가 근거로 Nginx 접속 기록을 확인합니다. 외부 요청이 기록되지 않았으면 Nginx에 도달하기 전에 막힌 것입니다.

```console
$ sudo tail -n 2 /var/log/nginx/access.log
14.5.x.x - - [22/Dec/2026:18:24:02 +0000] "GET /favicon.ico HTTP/1.1" 404 181 (브라우저 정보 생략)
127.0.0.1 - - [22/Dec/2026:18:24:35 +0000] "GET /health HTTP/1.1" 200 3 "-" "curl/8.18.0"
```

장애 중 외부에서 요청한 시각은 18:24:23이지만 기록에 없습니다. 18:24:02는 규칙을 제거하기 전의 요청이고, 18:24:35는 서버 안에서 보낸 요청입니다.

### 조치 후 확인

```console
PS> curl.exe -i --max-time 10 http://43.202.2.43/health
HTTP/1.1 200 OK
Server: nginx
Date: Tue, 22 Dec 2026 18:24:45 GMT
Content-Type: text/plain
Content-Length: 3
Connection: keep-alive

OK
```

## 2. 권한이 없어 작업이 거부됨

최소 권한 정책이 동작하는지 확인하려고 허용하지 않은 작업을 실행했습니다. `--dry-run`을 사용해 실제로 만들지는 않습니다.

| 단계 | 내용 |
| --- | --- |
| 재현 | `bash infra.sh deny-test` (`t3.small` 생성 요청), `aws s3 ls` |
| 증상 | 아래 메시지 참고 |
| 가설 | IAM 정책에서 허용하지 않은 작업이라 거부되었다 |
| 검증 | 정책의 `ec2:InstanceType` 조건은 `t3.micro`만 허용하고, S3 권한은 정책에 없음. 같은 사용자로 `t3.micro`는 생성됨 |
| 조치 | 실습에 필요하지 않은 권한이므로 추가하지 않음 |
| 결과 | 두 요청 모두 거부되어 최소 권한이 적용된 것을 확인 |
| 재발 방지 | 권한 오류가 나면 메시지에서 작업 이름을 찾고, 꼭 필요한 작업만 정책에 추가. 관리자 권한으로 해결하지 않음 |

```console
$ bash infra.sh deny-test
$ aws ec2 run-instances --dry-run --image-id ami-061e01452fc3cd145 --instance-type t3.small
aws: [ERROR]: An error occurred (UnauthorizedOperation) when calling the RunInstances operation: You are not authorized to perform this operation. User: arn:aws:iam::948124473100:user/practice-user is not authorized to perform: ec2:RunInstances on resource: arn:aws:ec2:ap-northeast-2:948124473100:instance/* because no identity-based policy allows the ec2:RunInstances action. (암호화된 상세 메시지 생략)
$ aws s3 ls
aws: [ERROR]: An error occurred (AccessDenied) when calling the ListBuckets operation: User: arn:aws:iam::948124473100:user/practice-user is not authorized to perform: s3:ListAllMyBuckets because no identity-based policy allows the s3:ListAllMyBuckets action
```

## 3. 배포 직후 헬스체크가 404를 반환함

일부러 만든 장애가 아니라 처음 배포할 때 실제로 발생한 오류입니다.

| 단계 | 내용 |
| --- | --- |
| 증상 | `setup-nginx.sh`의 마지막 확인에서 `/`는 200인데 `/health`는 404가 나옴. 1초 뒤 외부에서 호출하니 200이 나옴 |
| 가설 | ① `/health` 설정이 잘못되었다 ② 새 설정이 적용되기 전에 확인했다 |
| 검증 | 같은 설정으로 곧 200이 나왔으므로 ①은 아님. 접속 기록에서 `/`의 응답 크기가 615바이트로, 내 사이트(5461바이트)가 아니라 Nginx 기본 페이지의 크기와 같음. 이전 설정이 응답한 것이므로 ②가 원인 |
| 조치 | 스크립트의 `systemctl reload-or-restart nginx`를 `systemctl restart nginx`로 변경 |
| 결과 | 설치 직후 상태로 되돌려 3번 다시 실행했고 모두 200 |
| 재발 방지 | 상태 코드만 보지 않고 응답 내용이나 크기도 확인. `/`가 200이어도 다른 페이지일 수 있음 |

`reload`는 기존 연결을 끊지 않으려고 이전 프로세스를 잠시 유지합니다. 그래서 명령이 끝난 직후의 요청은 이전 설정으로 처리될 수 있습니다.

```text
$ sudo head -5 /var/log/nginx/access.log
::1 - - [22/Dec/2026:18:23:15 +0000] "GET / HTTP/1.1" 200 615 "-" "curl/8.18.0"
::1 - - [22/Dec/2026:18:23:15 +0000] "GET /health HTTP/1.1" 404 162 "-" "curl/8.18.0"
127.0.0.1 - - [22/Dec/2026:18:23:15 +0000] "HEAD / HTTP/1.1" 200 0 "-" "curl/8.18.0"
14.5.x.x - - [22/Dec/2026:18:23:16 +0000] "GET /health HTTP/1.1" 200 3 "-" "curl/8.23.0"
14.5.x.x - - [22/Dec/2026:18:23:16 +0000] "GET / HTTP/1.1" 200 5461 "-" "curl/8.23.0"
$ wc -c /var/www/html/*.html ~/app/site/index.html
 615 /var/www/html/index.nginx-debian.html
5461 /home/ubuntu/app/site/index.html
```

## 4. 삭제 스크립트가 Route Table에서 멈춤

실제 계정에 사용하기 전에 `infra.sh`를 모의 AWS 서버(moto)로 시험하면서 발견한 오류입니다. 실제 AWS에서 발생한 오류는 아닙니다.

| 단계 | 내용 |
| --- | --- |
| 증상 | `delete` 실행 중 Route Table을 삭제할 때 멈춰서 Internet Gateway와 VPC가 남음 |
| 가설 | Route Table과 서브넷의 연결이 남아 있어서 삭제할 수 없다 |
| 검증 | 오류 코드 `DependencyViolation`은 다른 자원이 사용 중이라는 뜻이며, 스크립트에 연결을 해제하는 단계가 없었음 |
| 조치 | 서브넷을 삭제하기 전에 `disassociate-route-table`을 실행하도록 추가하고, IAM 정책에 `ec2:DisassociateRouteTable`을 추가 |
| 결과 | 다시 시험해 VPC까지 모두 삭제됨 |
| 재발 방지 | 만들 때 연결한 자원은 삭제하기 전에 연결부터 해제하고, 삭제 스크립트는 모의 환경에서 먼저 시험 |

```text
$ aws ec2 delete-route-table --route-table-id rtb-0994dcac0d2cf4971
An error occurred (DependencyViolation) when calling the DeleteRouteTable operation: The routeTable 'rtb-0994dcac0d2cf4971' has dependencies and cannot be deleted.
```
