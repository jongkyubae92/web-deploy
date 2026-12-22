# 구성 및 배포 실행 기록

- 실습 날짜 : 2026-12-23 (명령 출력의 GMT, UTC 시각에 9시간을 더하면 한국 시각)
- 리전 : 아시아 태평양(서울) ap-northeast-2
- 내 공인 IP는 개인 정보이므로 뒤의 두 자리를 `x`로 가립니다.

## 1. IAM 사용자와 권한

- 사용자 : `practice-user` (루트 사용자가 아님)
- 연결한 정책 : `web-deploy-policy`([내용](../infra/iam-policy.json)), `AWSCloudShellFullAccess`

```console
$ aws sts get-caller-identity
{
    "UserId": "AIDA5ZQE7K4GNTLAHK2Q6",
    "Account": "948124473100",
    "Arn": "arn:aws:iam::948124473100:user/practice-user"
}
```

## 2. 인프라 생성

```console
$ bash infra.sh create <내 IP> "<공개 키>"
== 1. VPC와 퍼블릭 서브넷
$ aws ec2 create-vpc --cidr-block 10.0.0.0/16 (태그 옵션 생략)
$ aws ec2 create-subnet --vpc-id vpc-0394da4f88bc0d347 --cidr-block 10.0.1.0/24 --availability-zone ap-northeast-2a (태그 옵션 생략)
$ aws ec2 modify-subnet-attribute --subnet-id subnet-0bc5cca7cb27ceeed --map-public-ip-on-launch
== 2. 인터넷 게이트웨이와 라우팅
$ aws ec2 create-internet-gateway (태그 옵션 생략)
$ aws ec2 attach-internet-gateway --internet-gateway-id igw-0c4e8c71876d7b922 --vpc-id vpc-0394da4f88bc0d347
$ aws ec2 create-route-table --vpc-id vpc-0394da4f88bc0d347 (태그 옵션 생략)
$ aws ec2 create-route --route-table-id rtb-01c841537bed82864 --destination-cidr-block 0.0.0.0/0 --gateway-id igw-0c4e8c71876d7b922
$ aws ec2 associate-route-table --route-table-id rtb-01c841537bed82864 --subnet-id subnet-0bc5cca7cb27ceeed
== 3. 보안 그룹: HTTP는 전체, SSH는 내 IP만
$ aws ec2 create-security-group --group-name web-deploy-sg --vpc-id vpc-0394da4f88bc0d347 (설명과 태그 옵션 생략)
$ aws ec2 authorize-security-group-ingress --group-id sg-0822ebcdb7a20f633 --protocol tcp --port 80 --cidr 0.0.0.0/0
$ aws ec2 authorize-security-group-ingress --group-id sg-0822ebcdb7a20f633 --protocol tcp --port 22 --cidr 14.5.x.x/32
== 4. 키페어(공개 키)와 EC2
$ aws ec2 import-key-pair --key-name web-deploy-key (공개 키와 태그 옵션 생략)
$ aws ec2 run-instances --image-id ami-061e01452fc3cd145 --instance-type t3.micro --key-name web-deploy-key --subnet-id subnet-0bc5cca7cb27ceeed --security-group-ids sg-0822ebcdb7a20f633 --credit-specification CpuCredits=standard --metadata-options HttpTokens=required --block-device-mappings DeviceName=/dev/sda1,Ebs={VolumeSize=8,VolumeType=gp3,DeleteOnTermination=true} (태그 옵션 생략)
인스턴스가 켜질 때까지 기다립니다.
조회 시각: 2026-12-23 03:22:19 (한국 시각), 리전: ap-northeast-2
```

생성이 끝난 뒤 조회한 결과입니다. 조회 명령은 자원 이름으로 줄여 적었습니다.

```text
인스턴스
[
    {
        "ID": "i-074778c8f9e62beef",
        "Type": "t3.micro",
        "State": "running",
        "PublicIP": "43.202.2.43",
        "Launch": "2026-12-22T18:20:18+00:00"
    }
]
VPC
[
    {
        "ID": "vpc-0394da4f88bc0d347",
        "Cidr": "10.0.0.0/16"
    }
]
서브넷
[
    {
        "ID": "subnet-0bc5cca7cb27ceeed",
        "Cidr": "10.0.1.0/24",
        "AutoPublicIP": true
    }
]
Internet Gateway
[
    {
        "ID": "igw-0c4e8c71876d7b922",
        "AttachedVpc": "vpc-0394da4f88bc0d347"
    }
]
Route Table
[
    {
        "ID": "rtb-01c841537bed82864",
        "Subnet": [
            "subnet-0bc5cca7cb27ceeed"
        ],
        "Routes": [
            {
                "To": "10.0.0.0/16",
                "Via": "local"
            },
            {
                "To": "0.0.0.0/0",
                "Via": "igw-0c4e8c71876d7b922"
            }
        ]
    }
]
보안 그룹
[
    {
        "ID": "sg-0822ebcdb7a20f633",
        "Inbound": [
            {
                "Proto": "tcp",
                "From": 80,
                "To": 80,
                "Source": [
                    "0.0.0.0/0"
                ]
            },
            {
                "Proto": "tcp",
                "From": 22,
                "To": 22,
                "Source": [
                    "14.5.x.x/32"
                ]
            }
        ]
    }
]
EBS 볼륨
[
    {
        "ID": "vol-052274334fd03a0ca",
        "Size": 8,
        "State": "in-use"
    }
]
Elastic IP: []
NAT Gateway: []
```

확인할 내용:

- [x] Route Table에 `0.0.0.0/0 → igw-...` 경로가 있음
- [x] 80번 출처는 `0.0.0.0/0`, 22번 출처는 내 IP `/32`
- [x] 전체 포트를 허용하는 규칙이 없음

## 3. SSH 접속과 아웃바운드 통신

```console
$ hostname; whoami
ip-10-0-1-97
ubuntu
$ curl -sS -o /dev/null -w '%{http_code}\n' https://example.com
200
```

## 4. 웹 서버 설치와 내부 응답

```console
$ sudo bash ~/app/server/setup-nginx.sh
(설치 출력 생략)
nginx: active
localhost: 200
OK
health: 200
$ systemctl is-active nginx
active
$ curl -I http://localhost
HTTP/1.1 200 OK
Server: nginx
Date: Tue, 22 Dec 2026 18:23:15 GMT
Content-Type: text/html
Content-Length: 5461
Last-Modified: Tue, 22 Dec 2026 18:23:13 GMT
Connection: keep-alive
ETag: "6b2ac011-1555"
Accept-Ranges: bytes
```

처음 실행했을 때는 `health: 404`가 나왔습니다. 위 출력은 스크립트를 고친 뒤의 결과이며, 원인은 [트러블슈팅 보고서](troubleshooting.md) 3번에 기록했습니다.

## 5. 외부 접속 (내 컴퓨터)

```console
PS> curl.exe -i http://43.202.2.43/health
HTTP/1.1 200 OK
Server: nginx
Date: Tue, 22 Dec 2026 18:23:48 GMT
Content-Type: text/plain
Content-Length: 3
Connection: keep-alive

OK
```

## 6. 보너스 (선택)

```console
$ sudo bash ~/app/server/setup-docker.sh
(설치와 이미지 빌드 출력 생략)
Successfully tagged web-deploy:1.0
CONTAINER ID   IMAGE            COMMAND                  CREATED         STATUS         PORTS                                 NAMES
8ab5706e7daa   web-deploy:1.0   "/docker-entrypoint.…"   2 seconds ago   Up 2 seconds   0.0.0.0:80->80/tcp, [::]:80->80/tcp   web
localhost: 200
OK
health: 200
$ systemctl is-active nginx
inactive
$ sudo bash ~/app/server/setup-https.sh jongkyu.duckdns.org --agree-tos --non-interactive
(설치 출력 생략)
Successfully received certificate.
This certificate expires on 2027-03-22.
CONTAINER ID   IMAGE            COMMAND                  CREATED         STATUS         PORTS                                                                          NAMES
7a1c0e00b2e6   web-deploy:1.0   "/docker-entrypoint.…"   2 seconds ago   Up 2 seconds   0.0.0.0:80->80/tcp, [::]:80->80/tcp, 0.0.0.0:443->443/tcp, [::]:443->443/tcp   web
OK
https health: 200
Congratulations, all simulated renewals succeeded:
  /etc/letsencrypt/live/jongkyu.duckdns.org/fullchain.pem (success)
```

HTTPS를 받기 위해 보안 그룹에 443번 규칙을 추가했습니다.

```console
$ bash infra.sh open-https
$ aws ec2 describe-security-groups --filters Name=tag:Project,Values=web-deploy --query 'SecurityGroups[].IpPermissions[].[FromPort,IpRanges[0].CidrIp]' --output text
80      0.0.0.0/0
22      14.5.x.x/32
443     0.0.0.0/0
```

내 컴퓨터에서 확인한 인증서와 응답입니다.

```console
$ curl -i https://jongkyu.duckdns.org/health
HTTP/1.1 200 OK
Server: nginx
Date: Tue, 22 Dec 2026 18:30:52 GMT
Content-Type: text/plain
Content-Length: 3
Connection: keep-alive

OK
$ openssl s_client -connect jongkyu.duckdns.org:443 | openssl x509 -noout -subject -issuer -dates
subject=CN=jongkyu.duckdns.org
issuer=C=US, O=Let's Encrypt, CN=YE1
notBefore=Dec 22 17:31:52 2026 GMT
notAfter=Mar 22 17:31:51 2027 GMT
```
