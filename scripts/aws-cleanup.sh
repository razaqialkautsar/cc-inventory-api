#!/usr/bin/env bash
# Hapus semua resource yang dibuat scripts/aws-provision.sh, dengan urutan yang benar.
#   STATE_FILE=/path/.aws-state bash scripts/aws-cleanup.sh
# Resource dicari lewat nama/tag, jadi tetap jalan walau STATE_FILE tidak ada.

set -uo pipefail
export MSYS_NO_PATHCONV=1 AWS_PAGER=""
AWS="${AWS:-aws}"
REGION="${AWS_REGION:-us-east-1}"
aws_() { "$AWS" --region "$REGION" "$@" | tr -d '\r'; }
log() { echo "[$(date '+%H:%M:%S')] $*"; }

VPC=$(aws_ ec2 describe-vpcs --filters Name=tag:Name,Values=inventory-vpc --query 'Vpcs[0].VpcId' --output text)

log "1. Terminate EC2 inventory-api-server"
IDS=$(aws_ ec2 describe-instances --filters Name=tag:Name,Values=inventory-api-server Name=instance-state-name,Values=pending,running,stopping,stopped \
  --query 'Reservations[].Instances[].InstanceId' --output text)
if [ -n "$IDS" ]; then
  aws_ ec2 terminate-instances --instance-ids $IDS >/dev/null
  aws_ ec2 wait instance-terminated --instance-ids $IDS
  log "   $IDS terminated"
fi

log "2. Delete RDS inventory-db (tanpa final snapshot, tanpa retain backup)"
if aws_ rds describe-db-instances --db-instance-identifier inventory-db >/dev/null 2>&1; then
  aws_ rds delete-db-instance --db-instance-identifier inventory-db --skip-final-snapshot --delete-automated-backups >/dev/null
  aws_ rds wait db-instance-deleted --db-instance-identifier inventory-db
  log "   inventory-db terhapus"
fi

log "3. DB subnet group"
aws_ rds delete-db-subnet-group --db-subnet-group-name inventory-db-subnet-group 2>/dev/null && log "   terhapus"

if [ "$VPC" != "None" ] && [ -n "$VPC" ]; then
  log "4. Security group (RDS dulu karena merujuk SG EC2)"
  for name in inventory-rds-sg inventory-ec2-sg; do
    sg=$(aws_ ec2 describe-security-groups --filters Name=vpc-id,Values="$VPC" Name=group-name,Values=$name --query 'SecurityGroups[0].GroupId' --output text)
    [ "$sg" != "None" ] && aws_ ec2 delete-security-group --group-id "$sg" && log "   $name $sg terhapus"
  done

  log "5. Subnet, route table, internet gateway, VPC"
  for s in $(aws_ ec2 describe-subnets --filters Name=vpc-id,Values="$VPC" --query 'Subnets[].SubnetId' --output text); do
    aws_ ec2 delete-subnet --subnet-id "$s"
  done
  for rt in $(aws_ ec2 describe-route-tables --filters Name=vpc-id,Values="$VPC" --query 'RouteTables[?Associations[0].Main!=`true`].RouteTableId' --output text); do
    aws_ ec2 delete-route-table --route-table-id "$rt"
  done
  for igw in $(aws_ ec2 describe-internet-gateways --filters Name=attachment.vpc-id,Values="$VPC" --query 'InternetGateways[].InternetGatewayId' --output text); do
    aws_ ec2 detach-internet-gateway --internet-gateway-id "$igw" --vpc-id "$VPC"
    aws_ ec2 delete-internet-gateway --internet-gateway-id "$igw"
  done
  aws_ ec2 delete-vpc --vpc-id "$VPC" && log "   $VPC terhapus"
fi

log "6. Verifikasi"
echo "   EC2 inventory (non-terminated): $(aws_ ec2 describe-instances --filters Name=tag:Name,Values=inventory-api-server Name=instance-state-name,Values=pending,running,stopping,stopped --query 'length(Reservations[].Instances[])' --output text)"
echo "   RDS instances                 : $(aws_ rds describe-db-instances --query 'length(DBInstances[?DBInstanceIdentifier==`inventory-db`])' --output text)"
echo "   RDS snapshots inventory-db    : $(aws_ rds describe-db-snapshots --db-instance-identifier inventory-db --query 'length(DBSnapshots)' --output text 2>/dev/null || echo 0)"
echo "   VPC inventory-vpc             : $(aws_ ec2 describe-vpcs --filters Name=tag:Name,Values=inventory-vpc --query 'length(Vpcs)' --output text)"
echo "   Elastic IP                    : $(aws_ ec2 describe-addresses --query 'length(Addresses)' --output text)"
echo "   EBS volume tersisa (available): $(aws_ ec2 describe-volumes --filters Name=status,Values=available --query 'length(Volumes)' --output text)"
