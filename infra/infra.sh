#!/usr/bin/env bash
# 실습 인프라를 만들고, 조회하고, 삭제한다. AWS CloudShell에서 실행한다.
# 만드는 자원에는 모두 Project=web-deploy 태그를 붙이고, 삭제할 때 이 태그로 찾는다.
set -euo pipefail

export AWS_DEFAULT_REGION=ap-northeast-2 AWS_REGION=ap-northeast-2 AWS_PAGER=""
PROJECT=web-deploy
TAG_FILTER="Name=tag:Project,Values=$PROJECT"

usage() {
  cat <<'U'
사용법: bash infra.sh <명령>
  create <내 공인 IP> "<공개 키>"  VPC부터 EC2까지 생성
  status                          남아 있는 자원 조회
  open-http | close-http          80번 포트 규칙 추가 / 제거 (장애 재현용)
  open-https                      443번 포트 규칙 추가 (보너스)
  set-ssh-ip <내 공인 IP>         SSH 허용 IP 교체
  deny-test                       허용하지 않은 유형(t3.small)이 거부되는지 확인
  delete                          실습 자원 모두 삭제
U
  exit 1
}

# 실행하는 명령을 화면에 보여 준 뒤 실행한다 (기록용)
run() { echo "\$ $*" >&2; "$@"; }
ec2() { run aws ec2 "$@"; }
tags() { echo "ResourceType=$1,Tags=[{Key=Name,Value=$PROJECT-$2},{Key=Project,Value=$PROJECT}]"; }

# 태그로 자원 ID 찾기: find_ids <describe 명령> <JMESPath>
find_ids() { aws ec2 "$1" --filters "$TAG_FILTER" --query "$2" --output text; }
sg_id() {
  local id; id=$(find_ids describe-security-groups 'SecurityGroups[].GroupId')
  [ -n "$id" ] || { echo "보안 그룹이 없습니다. create를 먼저 실행하세요." >&2; return 1; }
  echo "$id"
}
check_ip() {
  [[ "${1:-}" =~ ^([0-9]{1,3}\.){3}[0-9]{1,3}$ ]] && [ "$1" != 0.0.0.0 ] ||
    { echo "IPv4 주소 하나를 입력하세요. 예: 203.0.113.10" >&2; exit 1; }
}
latest_ubuntu() { # 099720109477 = Ubuntu 제작사 Canonical의 계정 번호
  aws ec2 describe-images --owners 099720109477 \
    --filters 'Name=name,Values=ubuntu/images/hvm-ssd-gp3/ubuntu-*-26.04-amd64-server-*' Name=state,Values=available \
    --query 'sort_by(Images,&CreationDate)[-1].ImageId' --output text
}

create() {
  check_ip "${1:-}"
  [[ "${2:-}" == ssh-* ]] || { echo "공개 키는 ssh-로 시작해야 하며 따옴표로 감싸야 합니다." >&2; exit 1; }
  [ -z "$(find_ids describe-vpcs 'Vpcs[].VpcId')" ] ||
    { echo "이미 만든 자원이 있습니다. status로 확인하고, 다시 만들려면 delete부터 실행하세요." >&2; exit 1; }
  local ami vpc subnet igw rtb sg id keyfile
  ami=$(latest_ubuntu)
  [[ "$ami" == ami-* ]] || { echo "Ubuntu 26.04 이미지를 찾지 못했습니다." >&2; exit 1; }

  echo "== 1. VPC와 퍼블릭 서브넷"
  vpc=$(ec2 create-vpc --cidr-block 10.0.0.0/16 --tag-specifications "$(tags vpc vpc)" --query Vpc.VpcId --output text)
  aws ec2 wait vpc-available --vpc-ids "$vpc"
  subnet=$(ec2 create-subnet --vpc-id "$vpc" --cidr-block 10.0.1.0/24 --availability-zone ap-northeast-2a \
    --tag-specifications "$(tags subnet public-subnet)" --query Subnet.SubnetId --output text)
  ec2 modify-subnet-attribute --subnet-id "$subnet" --map-public-ip-on-launch

  echo "== 2. 인터넷 게이트웨이와 라우팅"
  igw=$(ec2 create-internet-gateway --tag-specifications "$(tags internet-gateway igw)" --query InternetGateway.InternetGatewayId --output text)
  ec2 attach-internet-gateway --internet-gateway-id "$igw" --vpc-id "$vpc"
  rtb=$(ec2 create-route-table --vpc-id "$vpc" --tag-specifications "$(tags route-table public-rtb)" --query RouteTable.RouteTableId --output text)
  ec2 create-route --route-table-id "$rtb" --destination-cidr-block 0.0.0.0/0 --gateway-id "$igw" >/dev/null
  ec2 associate-route-table --route-table-id "$rtb" --subnet-id "$subnet" >/dev/null

  echo "== 3. 보안 그룹: HTTP는 전체, SSH는 내 IP만"
  sg=$(ec2 create-security-group --group-name "$PROJECT-sg" --description "HTTP from anywhere, SSH from my IP" --vpc-id "$vpc" \
    --tag-specifications "$(tags security-group sg)" --query GroupId --output text)
  ec2 authorize-security-group-ingress --group-id "$sg" --protocol tcp --port 80 --cidr 0.0.0.0/0 >/dev/null
  ec2 authorize-security-group-ingress --group-id "$sg" --protocol tcp --port 22 --cidr "$1/32" >/dev/null

  echo "== 4. 키페어(공개 키)와 EC2"
  keyfile=$(mktemp); echo "$2" > "$keyfile"
  ec2 import-key-pair --key-name "$PROJECT-key" --public-key-material "fileb://$keyfile" \
    --tag-specifications "$(tags key-pair key)" >/dev/null
  rm -f "$keyfile"
  id=$(ec2 run-instances --image-id "$ami" --instance-type t3.micro --key-name "$PROJECT-key" \
    --subnet-id "$subnet" --security-group-ids "$sg" \
    --credit-specification CpuCredits=standard --metadata-options HttpTokens=required \
    --block-device-mappings 'DeviceName=/dev/sda1,Ebs={VolumeSize=8,VolumeType=gp3,DeleteOnTermination=true}' \
    --tag-specifications "$(tags instance server)" "$(tags volume disk)" --query 'Instances[0].InstanceId' --output text)
  echo "인스턴스가 켜질 때까지 기다립니다."
  aws ec2 wait instance-status-ok --instance-ids "$id"
  status
}

status() {
  echo "조회 시각: $(TZ=KST-9 date '+%F %T') (한국 시각), 리전: $AWS_REGION"
  echo "== 실습 자원 (태그 Project=$PROJECT)"
  ec2 describe-instances --filters "$TAG_FILTER" --query 'Reservations[].Instances[].{ID:InstanceId,Type:InstanceType,State:State.Name,PublicIP:PublicIpAddress,Launch:LaunchTime}' --output json
  ec2 describe-vpcs --filters "$TAG_FILTER" --query 'Vpcs[].{ID:VpcId,Cidr:CidrBlock}' --output json
  ec2 describe-subnets --filters "$TAG_FILTER" --query 'Subnets[].{ID:SubnetId,Cidr:CidrBlock,AutoPublicIP:MapPublicIpOnLaunch}' --output json
  ec2 describe-internet-gateways --filters "$TAG_FILTER" --query 'InternetGateways[].{ID:InternetGatewayId,AttachedVpc:Attachments[0].VpcId}' --output json
  ec2 describe-route-tables --filters "$TAG_FILTER" --query 'RouteTables[].{ID:RouteTableId,Subnet:Associations[].SubnetId,Routes:Routes[].{To:DestinationCidrBlock,Via:GatewayId}}' --output json
  ec2 describe-security-groups --filters "$TAG_FILTER" --query 'SecurityGroups[].{ID:GroupId,Inbound:IpPermissions[].{Proto:IpProtocol,From:FromPort,To:ToPort,Source:IpRanges[].CidrIp}}' --output json
  ec2 describe-key-pairs --filters "$TAG_FILTER" --query 'KeyPairs[].KeyName' --output json
  echo "== 과금 위험 자원 (서울 리전 전체)"
  ec2 describe-volumes --query 'Volumes[].{ID:VolumeId,Size:Size,State:State}' --output json
  ec2 describe-addresses --query 'Addresses[].PublicIp' --output json
  ec2 describe-nat-gateways --filter Name=state,Values=pending,available,deleting --query 'NatGateways[].NatGatewayId' --output json
  # ELB와 RDS는 네트워크 인터페이스를 만들므로 이 목록이 비면 둘 다 없는 것이다
  ec2 describe-network-interfaces --query 'NetworkInterfaces[].{ID:NetworkInterfaceId,For:Description}' --output json
}

set_ssh_ip() {
  check_ip "${1:-}"
  local sg old; sg=$(sg_id)
  old=$(aws ec2 describe-security-groups --group-ids "$sg" --query 'SecurityGroups[0].IpPermissions[?FromPort==`22`].IpRanges[].CidrIp' --output text)
  for cidr in $old; do ec2 revoke-security-group-ingress --group-id "$sg" --protocol tcp --port 22 --cidr "$cidr" >/dev/null; done
  ec2 authorize-security-group-ingress --group-id "$sg" --protocol tcp --port 22 --cidr "$1/32" >/dev/null
  echo "SSH 허용 IP를 $1/32로 바꿨습니다."
}

port_rule() { # port_rule <authorize|revoke> <포트>
  local sg; sg=$(sg_id)
  ec2 "$1-security-group-ingress" --group-id "$sg" --protocol tcp --port "$2" --cidr 0.0.0.0/0 --output json
}

deny_test() {
  local ami; ami=$(latest_ubuntu)
  # --dry-run: 권한만 검사하고 실제로 만들지는 않는다. 거부되어야 정상이다.
  ec2 run-instances --dry-run --image-id "$ami" --instance-type t3.small || true
}

delete() {
  local answer ids vpc
  read -rp "$PROJECT 태그가 붙은 자원을 모두 삭제합니다. 되돌릴 수 없습니다. 계속하려면 delete 입력: " answer
  [ "$answer" = delete ] || { echo "취소했습니다."; exit 1; }

  echo "== 1. EC2 (디스크와 퍼블릭 IP도 함께 정리됨)"
  ids=$(aws ec2 describe-instances --filters "$TAG_FILTER" Name=instance-state-name,Values=pending,running,stopping,stopped,shutting-down \
    --query 'Reservations[].Instances[].InstanceId' --output text)
  if [ -n "$ids" ]; then
    ec2 terminate-instances --instance-ids $ids >/dev/null
    aws ec2 wait instance-terminated --instance-ids $ids
  fi
  for id in $(aws ec2 describe-volumes --filters "$TAG_FILTER" Name=status,Values=available --query 'Volumes[].VolumeId' --output text); do
    ec2 delete-volume --volume-id "$id"
  done
  echo "== 2. 키페어와 보안 그룹"
  for id in $(find_ids describe-key-pairs 'KeyPairs[].KeyName'); do ec2 delete-key-pair --key-name "$id" >/dev/null; done
  for id in $(find_ids describe-security-groups 'SecurityGroups[].GroupId'); do ec2 delete-security-group --group-id "$id" >/dev/null; done
  echo "== 3. 서브넷과 라우팅 테이블"
  for id in $(find_ids describe-route-tables 'RouteTables[].Associations[].RouteTableAssociationId'); do ec2 disassociate-route-table --association-id "$id"; done
  for id in $(find_ids describe-subnets 'Subnets[].SubnetId'); do ec2 delete-subnet --subnet-id "$id"; done
  for id in $(find_ids describe-route-tables 'RouteTables[].RouteTableId'); do ec2 delete-route-table --route-table-id "$id"; done
  echo "== 4. 인터넷 게이트웨이 분리 및 삭제"
  for id in $(find_ids describe-internet-gateways 'InternetGateways[].InternetGatewayId'); do
    vpc=$(aws ec2 describe-internet-gateways --internet-gateway-ids "$id" --query 'InternetGateways[0].Attachments[].VpcId' --output text)
    if [ -n "$vpc" ]; then ec2 detach-internet-gateway --internet-gateway-id "$id" --vpc-id "$vpc"; fi
    ec2 delete-internet-gateway --internet-gateway-id "$id"
  done
  echo "== 5. VPC"
  for id in $(find_ids describe-vpcs 'Vpcs[].VpcId'); do ec2 delete-vpc --vpc-id "$id"; done
  status
}

case "${1:-}" in
  create)     create "${2:-}" "${3:-}" ;;
  status)     status ;;
  open-http)  port_rule authorize 80 ;;
  close-http) port_rule revoke 80 ;;
  open-https) port_rule authorize 443 ;;
  set-ssh-ip) set_ssh_ip "${2:-}" ;;
  deny-test)  deny_test ;;
  delete)     delete ;;
  *)          usage ;;
esac
