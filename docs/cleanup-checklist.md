# 리소스 정리 체크리스트

- 리전 : 아시아 태평양(서울) ap-northeast-2
- 정리 후 조회한 시각 : 2026-12-23 03:34:56 (한국 시각)

## 1. 생성할 때 기록한 자원

| 자원 | 식별자 | 과금 | 연결된 자원 |
| --- | --- | --- | --- |
| EC2 | `i-074778c8f9e62beef` | **있음** | 서브넷, 보안 그룹, 키페어 |
| EBS 볼륨 | `vol-052274334fd03a0ca` | **있음** | EC2 (종료할 때 함께 삭제) |
| 퍼블릭 IPv4 (자동 할당) | `43.202.2.43` | **있음** | EC2 (종료할 때 자동 반환) |
| 보안 그룹 | `sg-0822ebcdb7a20f633` | 없음 | VPC |
| 키페어 | `web-deploy-key` | 없음 | 없음 |
| 서브넷 | `subnet-0bc5cca7cb27ceeed` | 없음 | VPC, Route Table |
| Route Table | `rtb-01c841537bed82864` | 없음 | VPC, Internet Gateway |
| Internet Gateway | `igw-0c4e8c71876d7b922` | 없음 | VPC |
| VPC | `vpc-0394da4f88bc0d347` | 없음 | 없음 |

## 2. 정리 확인

삭제한 순서대로 적었습니다. 근거는 3번 출력입니다.

- [x] EC2 : `terminated` 상태
- [x] EBS 볼륨 : 미사용 볼륨을 포함해 0개
- [x] Elastic IP : 0개 (할당하지 않음)
- [x] 키페어 : 0개, 내 컴퓨터의 키 파일도 삭제
- [x] 보안 그룹 : 삭제
- [x] 서브넷, Route Table : 삭제
- [x] Internet Gateway : VPC에서 분리한 뒤 삭제
- [x] VPC : 삭제
- [x] NAT Gateway : 0개 (만들지 않음)
- [x] ELB/ALB, RDS : 만들지 않음. 두 서비스가 사용하는 네트워크 인터페이스도 0개
- [x] (보너스) 무료 서브도메인 : `jongkyu.duckdns.org` 삭제 (2026-12-23 04:14 조회 결과 존재하지 않는 도메인)
- [x] 과금 : 비용이 발생하는 자원이 남아 있지 않음 (Billing 화면의 금액은 반영에 하루 정도 걸려 이후 확인 예정)

## 3. 정리 후 조회 결과

조회 명령의 필터와 출력 옵션은 생략했습니다. 전체 명령은 [infra.sh](../infra/infra.sh)의 `status`에 있습니다.

```console
$ bash infra.sh delete
== 1. EC2 (디스크와 퍼블릭 IP도 함께 정리됨)
$ aws ec2 terminate-instances --instance-ids i-074778c8f9e62beef
== 2. 키페어와 보안 그룹
$ aws ec2 delete-key-pair --key-name web-deploy-key
$ aws ec2 delete-security-group --group-id sg-0822ebcdb7a20f633
== 3. 서브넷과 라우팅 테이블
$ aws ec2 disassociate-route-table --association-id rtbassoc-0df526e7b02629199
$ aws ec2 delete-subnet --subnet-id subnet-0bc5cca7cb27ceeed
$ aws ec2 delete-route-table --route-table-id rtb-01c841537bed82864
== 4. 인터넷 게이트웨이 분리 및 삭제
$ aws ec2 detach-internet-gateway --internet-gateway-id igw-0c4e8c71876d7b922 --vpc-id vpc-0394da4f88bc0d347
$ aws ec2 delete-internet-gateway --internet-gateway-id igw-0c4e8c71876d7b922
== 5. VPC
$ aws ec2 delete-vpc --vpc-id vpc-0394da4f88bc0d347
조회 시각: 2026-12-23 03:34:56 (한국 시각), 리전: ap-northeast-2
== 실습 자원 (태그 Project=web-deploy)
$ aws ec2 describe-instances
[
    {
        "ID": "i-074778c8f9e62beef",
        "Type": "t3.micro",
        "State": "terminated",
        "PublicIP": null,
        "Launch": "2026-12-22T18:20:18+00:00"
    }
]
$ aws ec2 describe-vpcs
[]
$ aws ec2 describe-subnets
[]
$ aws ec2 describe-internet-gateways
[]
$ aws ec2 describe-route-tables
[]
$ aws ec2 describe-security-groups
[]
$ aws ec2 describe-key-pairs
[]
== 과금 위험 자원 (서울 리전 전체)
$ aws ec2 describe-volumes
[]
$ aws ec2 describe-addresses
[]
$ aws ec2 describe-nat-gateways
[]
$ aws ec2 describe-network-interfaces
[]
```
