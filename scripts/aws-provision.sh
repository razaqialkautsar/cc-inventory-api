#!/usr/bin/env bash
# Provision seluruh infrastruktur Inventory API dengan AWS CLI (alternatif dari langkah Console
# di docs/deployment-guide.md). Hasilnya sama: VPC, 2 SG, DB subnet group, RDS, EC2, lalu
# setup aplikasi di EC2 lewat SSM Run Command.
#
# Pemakaian (Git Bash / Linux, kredensial AWS sudah dikonfigurasi, region us-east-1):
#   DB_PASSWORD_FILE=/path/rahasia/db-password bash scripts/aws-provision.sh
#
# DB_PASSWORD_FILE berisi password master RDS (satu baris, huruf dan angka). File ini tidak
# boleh berada di dalam repo. Kalau file belum ada, password acak 24 karakter dibuat di sana.
# ID resource ditulis ke STATE_FILE (default: file .aws-state di sebelah DB_PASSWORD_FILE).

set -euo pipefail
export MSYS_NO_PATHCONV=1 AWS_PAGER=""
AWS="${AWS:-aws}"
REGION="${AWS_REGION:-us-east-1}"
: "${DB_PASSWORD_FILE:?isi DB_PASSWORD_FILE dengan path file password di luar repo}"
STATE_FILE="${STATE_FILE:-$(dirname "$DB_PASSWORD_FILE")/.aws-state}"
REPO_RAW="${REPO_RAW:-https://raw.githubusercontent.com/razaqialkautsar/cc-inventory-api/main}"

aws_() { "$AWS" --region "$REGION" "$@" | tr -d '\r'; }
# aws.exe di Windows tidak mengerti path /tmp Git Bash, jadi ubah ke path Windows kalau perlu
fpath() { if command -v cygpath >/dev/null 2>&1; then cygpath -m "$1"; else echo "$1"; fi; }
log() { echo "[$(date '+%H:%M:%S')] $*"; }
save() { echo "$1=$2" >> "$STATE_FILE"; }
tag() { echo "ResourceType=$1,Tags=[{Key=Name,Value=$2},{Key=Project,Value=cc-inventory-api}]"; }

if [ ! -s "$DB_PASSWORD_FILE" ]; then
  mkdir -p "$(dirname "$DB_PASSWORD_FILE")"
  node -e 'const c="ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz23456789";const b=require("crypto").randomBytes(24);process.stdout.write([...b].map(x=>c[x%c.length]).join(""))' > "$DB_PASSWORD_FILE"
  chmod 600 "$DB_PASSWORD_FILE"
  log "Password RDS acak dibuat di $DB_PASSWORD_FILE (tidak ditampilkan)"
fi
: > "$STATE_FILE"

log "1. VPC inventory-vpc"
VPC=$(aws_ ec2 create-vpc --cidr-block 10.0.0.0/16 --tag-specifications "$(tag vpc inventory-vpc)" --query Vpc.VpcId --output text)
aws_ ec2 modify-vpc-attribute --vpc-id "$VPC" --enable-dns-support '{"Value":true}'
aws_ ec2 modify-vpc-attribute --vpc-id "$VPC" --enable-dns-hostnames '{"Value":true}'
save VPC "$VPC"

IGW=$(aws_ ec2 create-internet-gateway --tag-specifications "$(tag internet-gateway inventory-igw)" --query InternetGateway.InternetGatewayId --output text)
aws_ ec2 attach-internet-gateway --internet-gateway-id "$IGW" --vpc-id "$VPC"
save IGW "$IGW"

subnet() { # nama cidr az
  aws_ ec2 create-subnet --vpc-id "$VPC" --cidr-block "$2" --availability-zone "$3" \
    --tag-specifications "$(tag subnet "$1")" --query Subnet.SubnetId --output text
}
PUB1=$(subnet inventory-subnet-public1-us-east-1a 10.0.0.0/20 us-east-1a)
PUB2=$(subnet inventory-subnet-public2-us-east-1b 10.0.16.0/20 us-east-1b)
PRIV1=$(subnet inventory-subnet-private1-us-east-1a 10.0.128.0/20 us-east-1a)
PRIV2=$(subnet inventory-subnet-private2-us-east-1b 10.0.144.0/20 us-east-1b)
save PUB1 "$PUB1"; save PUB2 "$PUB2"; save PRIV1 "$PRIV1"; save PRIV2 "$PRIV2"
for s in "$PUB1" "$PUB2"; do aws_ ec2 modify-subnet-attribute --subnet-id "$s" --map-public-ip-on-launch; done

RTB_PUB=$(aws_ ec2 create-route-table --vpc-id "$VPC" --tag-specifications "$(tag route-table inventory-rtb-public)" --query RouteTable.RouteTableId --output text)
aws_ ec2 create-route --route-table-id "$RTB_PUB" --destination-cidr-block 0.0.0.0/0 --gateway-id "$IGW" >/dev/null
for s in "$PUB1" "$PUB2"; do aws_ ec2 associate-route-table --route-table-id "$RTB_PUB" --subnet-id "$s" >/dev/null; done
save RTB_PUB "$RTB_PUB"
# Subnet private: route table sendiri, hanya route lokal (tanpa NAT, tanpa internet)
i=1
for s in "$PRIV1" "$PRIV2"; do
  az=$([ $i = 1 ] && echo us-east-1a || echo us-east-1b)
  rt=$(aws_ ec2 create-route-table --vpc-id "$VPC" --tag-specifications "$(tag route-table "inventory-rtb-private$i-$az")" --query RouteTable.RouteTableId --output text)
  aws_ ec2 associate-route-table --route-table-id "$rt" --subnet-id "$s" >/dev/null
  save "RTB_PRIV$i" "$rt"; i=$((i + 1))
done
log "   $VPC, subnet public $PUB1 $PUB2, private $PRIV1 $PRIV2"

log "2. Security group"
SG_EC2=$(aws_ ec2 create-security-group --group-name inventory-ec2-sg --description "Inventory API EC2: HTTP 3000" --vpc-id "$VPC" \
  --tag-specifications "$(tag security-group inventory-ec2-sg)" --query GroupId --output text)
aws_ ec2 authorize-security-group-ingress --group-id "$SG_EC2" \
  --ip-permissions 'IpProtocol=tcp,FromPort=3000,ToPort=3000,IpRanges=[{CidrIp=0.0.0.0/0,Description="API publik"}]' >/dev/null
SG_RDS=$(aws_ ec2 create-security-group --group-name inventory-rds-sg --description "Inventory RDS: MySQL dari EC2 saja" --vpc-id "$VPC" \
  --tag-specifications "$(tag security-group inventory-rds-sg)" --query GroupId --output text)
aws_ ec2 authorize-security-group-ingress --group-id "$SG_RDS" \
  --ip-permissions "IpProtocol=tcp,FromPort=3306,ToPort=3306,UserIdGroupPairs=[{GroupId=$SG_EC2,Description=\"Hanya dari inventory-ec2-sg\"}]" >/dev/null
save SG_EC2 "$SG_EC2"; save SG_RDS "$SG_RDS"
log "   inventory-ec2-sg $SG_EC2 (3000), inventory-rds-sg $SG_RDS (3306 dari SG EC2)"

log "3. DB subnet group"
aws_ rds create-db-subnet-group --db-subnet-group-name inventory-db-subnet-group \
  --db-subnet-group-description "Subnet private untuk inventory-db" --subnet-ids "$PRIV1" "$PRIV2" >/dev/null

log "4. RDS inventory-db"
ENGINE_VERSION=$(aws_ rds describe-orderable-db-instance-options --engine mysql --db-instance-class db.t4g.micro \
  --query "OrderableDBInstanceOptions[?starts_with(EngineVersion,'8.4')].EngineVersion" --output text | tr '\t' '\n' | sort -uV | tail -n1)
aws_ rds create-db-instance \
  --db-instance-identifier inventory-db \
  --engine mysql --engine-version "$ENGINE_VERSION" \
  --db-instance-class db.t4g.micro \
  --allocated-storage 20 --storage-type gp2 --no-storage-encrypted \
  --no-multi-az --no-publicly-accessible \
  --db-subnet-group-name inventory-db-subnet-group \
  --vpc-security-group-ids "$SG_RDS" \
  --db-name inventorydb \
  --master-username admin \
  --master-user-password "$(cat "$DB_PASSWORD_FILE")" \
  --backup-retention-period 1 \
  --no-deletion-protection \
  --tags Key=Name,Value=inventory-db Key=Project,Value=cc-inventory-api >/dev/null
log "   MySQL $ENGINE_VERSION, db.t4g.micro, 20 GiB gp2 (sedang dibuat)"

log "5. EC2 inventory-api-server"
AMI=$(aws_ ssm get-parameter --name /aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64 --query Parameter.Value --output text)
USER_DATA=$(mktemp)
printf '#!/bin/bash\ndnf update -y\ndnf install -y nodejs git mariadb105\n' > "$USER_DATA"
INSTANCE=$(aws_ ec2 run-instances --image-id "$AMI" --instance-type t3.micro \
  --subnet-id "$PUB1" --security-group-ids "$SG_EC2" --associate-public-ip-address \
  --iam-instance-profile Name=LabInstanceProfile \
  --block-device-mappings 'DeviceName=/dev/xvda,Ebs={VolumeSize=8,VolumeType=gp2,DeleteOnTermination=true}' \
  --metadata-options HttpTokens=required,HttpEndpoint=enabled \
  --user-data "file://$(fpath "$USER_DATA")" \
  --tag-specifications "$(tag instance inventory-api-server)" "$(tag volume inventory-api-server-root)" \
  --query 'Instances[0].InstanceId' --output text)
rm -f "$USER_DATA"
save INSTANCE "$INSTANCE"
log "   $INSTANCE ($AMI), tanpa key pair, IMDSv2 wajib"

log "6. Menunggu EC2 running dan RDS available (RDS biasanya 5-10 menit)"
aws_ ec2 wait instance-running --instance-ids "$INSTANCE"
PUBLIC_IP=$(aws_ ec2 describe-instances --instance-ids "$INSTANCE" --query 'Reservations[0].Instances[0].PublicIpAddress' --output text)
save PUBLIC_IP "$PUBLIC_IP"
log "   EC2 running, IP publik $PUBLIC_IP"
aws_ rds wait db-instance-available --db-instance-identifier inventory-db
RDS_ENDPOINT=$(aws_ rds describe-db-instances --db-instance-identifier inventory-db --query 'DBInstances[0].Endpoint.Address' --output text)
save RDS_ENDPOINT "$RDS_ENDPOINT"
log "   RDS available: $RDS_ENDPOINT"

log "7. Menunggu EC2 terdaftar di Systems Manager"
for _ in $(seq 1 60); do
  STATUS=$(aws_ ssm describe-instance-information --filters "Key=InstanceIds,Values=$INSTANCE" --query 'InstanceInformationList[0].PingStatus' --output text)
  [ "$STATUS" = "Online" ] && break
  sleep 10
done
log "   SSM: $STATUS"

log "8. Setup aplikasi lewat SSM Run Command"
PARAMS=$(mktemp)
node -e '
  const [pwFile, host, raw, out] = process.argv.slice(1);
  const pw = require("fs").readFileSync(pwFile, "utf8").trim();
  const cmd = [
    "set -e",
    "export HOME=/root",
    "curl -fsSL " + raw + "/scripts/setup-ec2.sh -o /tmp/setup-ec2.sh",
    "DB_HOST=" + host + " DB_USER=admin DB_PASSWORD=" + pw + " bash /tmp/setup-ec2.sh",
  ];
  require("fs").writeFileSync(out, JSON.stringify({ commands: cmd }));
' "$DB_PASSWORD_FILE" "$RDS_ENDPOINT" "$REPO_RAW" "$(fpath "$PARAMS")"
CMD_ID=$(aws_ ssm send-command --instance-ids "$INSTANCE" --document-name AWS-RunShellScript \
  --comment "setup inventory-api" --parameters "file://$(fpath "$PARAMS")" --query Command.CommandId --output text)
rm -f "$PARAMS"
for _ in $(seq 1 60); do
  ST=$(aws_ ssm get-command-invocation --command-id "$CMD_ID" --instance-id "$INSTANCE" --query Status --output text 2>/dev/null || echo Pending)
  case "$ST" in Success|Failed|Cancelled|TimedOut) break ;; esac
  sleep 5
done
aws_ ssm get-command-invocation --command-id "$CMD_ID" --instance-id "$INSTANCE" --query StandardOutputContent --output text | tail -n 25
log "   Run Command: $ST"

echo
log "Selesai. API: http://$PUBLIC_IP:3000/health"
log "State: $STATE_FILE"
