#!/bin/bash

# ECS Task Failure Debugging Script
set -e

REGION="us-gov-west-1"
PROFILE="odoss-dev"
CLUSTER="dev-ecs-cluster"
SERVICE="jupyter-service"

echo "🔍 ECS Task Failure Analysis"
echo "============================="

echo ""
echo "1️⃣ ECS Service Events (Recent Issues):"
echo "--------------------------------------"
aws ecs describe-services \
  --cluster $CLUSTER \
  --services $SERVICE \
  --region $REGION \
  --profile $PROFILE \
  --query "services[0].events[0:8]" \
  --output table

echo ""
echo "2️⃣ Recently Stopped/Failed Tasks:"
echo "--------------------------------"
STOPPED_TASKS=$(aws ecs list-tasks \
  --cluster $CLUSTER \
  --desired-status STOPPED \
  --region $REGION \
  --profile $PROFILE \
  --query "taskArns" \
  --output json)

if [ "$STOPPED_TASKS" != "[]" ]; then
  LATEST_STOPPED=$(echo $STOPPED_TASKS | jq -r '.[0]')
  echo "Latest stopped task: $LATEST_STOPPED"
  
  echo ""
  echo "Task failure details:"
  aws ecs describe-tasks \
    --cluster $CLUSTER \
    --tasks $LATEST_STOPPED \
    --region $REGION \
    --profile $PROFILE \
    --query "tasks[0].{StoppedReason:stoppedReason,StoppedAt:stoppedAt,LastStatus:lastStatus,DesiredStatus:desiredStatus,Containers:containers[*].{Name:name,ExitCode:exitCode,Reason:reason,LastStatus:lastStatus}}" \
    --output json | jq .
    
  echo ""
  echo "Container details:"
  aws ecs describe-tasks \
    --cluster $CLUSTER \
    --tasks $LATEST_STOPPED \
    --region $REGION \
    --profile $PROFILE \
    --query "tasks[0].containers[*].{Name:name,LastStatus:lastStatus,ExitCode:exitCode,Reason:reason}" \
    --output table
else
  echo "No recently stopped tasks found"
fi

echo ""
echo "3️⃣ Current Task Definition:"
echo "--------------------------"
TASK_DEF_ARN=$(aws ecs describe-services \
  --cluster $CLUSTER \
  --services $SERVICE \
  --region $REGION \
  --profile $PROFILE \
  --query "services[0].taskDefinition" \
  --output text)

echo "Task Definition: $TASK_DEF_ARN"

echo ""
echo "Task Definition Details:"
aws ecs describe-task-definition \
  --task-definition $TASK_DEF_ARN \
  --region $REGION \
  --profile $PROFILE \
  --query "taskDefinition.{Family:family,Revision:revision,Status:status,NetworkMode:networkMode,RequiresCompatibilities:requiresCompatibilities,Cpu:cpu,Memory:memory}" \
  --output table

echo ""
echo "Container Definition:"
aws ecs describe-task-definition \
  --task-definition $TASK_DEF_ARN \
  --region $REGION \
  --profile $PROFILE \
  --query "taskDefinition.containerDefinitions[0].{Name:name,Image:image,Cpu:cpu,Memory:memory,Essential:essential,PortMappings:portMappings}" \
  --output json | jq .

echo ""
echo "4️⃣ Network Configuration:"
echo "------------------------"
NETWORK_CONFIG=$(aws ecs describe-services \
  --cluster $CLUSTER \
  --services $SERVICE \
  --region $REGION \
  --profile $PROFILE \
  --query "services[0].networkConfiguration" \
  --output json)

echo "Network Configuration:"
echo $NETWORK_CONFIG | jq .

# Extract subnets and security groups
SUBNETS=$(echo $NETWORK_CONFIG | jq -r '.awsvpcConfiguration.subnets[]')
SECURITY_GROUPS=$(echo $NETWORK_CONFIG | jq -r '.awsvpcConfiguration.securityGroups[]')
ASSIGN_PUBLIC_IP=$(echo $NETWORK_CONFIG | jq -r '.awsvpcConfiguration.assignPublicIp')

echo ""
echo "Subnets in use: $SUBNETS"
echo "Security Groups: $SECURITY_GROUPS"  
echo "Assign Public IP: $ASSIGN_PUBLIC_IP"

echo ""
echo "5️⃣ Security Group Analysis:"
echo "---------------------------"
for SG in $SECURITY_GROUPS; do
  echo "Security Group: $SG"
  echo "Outbound Rules (for ECR/internet access):"
  aws ec2 describe-security-groups \
    --group-ids $SG \
    --region $REGION \
    --profile $PROFILE \
    --query "SecurityGroups[0].IpPermissionsEgress[*].{Protocol:IpProtocol,Port:FromPort,Destination:IpRanges[0].CidrIp}" \
    --output table
  echo ""
done

echo ""
echo "6️⃣ Subnet Analysis:"
echo "------------------"
for SUBNET in $SUBNETS; do
  echo "Subnet: $SUBNET"
  SUBNET_INFO=$(aws ec2 describe-subnets \
    --subnet-ids $SUBNET \
    --region $REGION \
    --profile $PROFILE \
    --query "Subnets[0]")
    
  AVAILABILITY_ZONE=$(echo $SUBNET_INFO | jq -r '.AvailabilityZone')
  AVAILABLE_IPS=$(echo $SUBNET_INFO | jq -r '.AvailableIpAddressCount')
  MAP_PUBLIC_IP=$(echo $SUBNET_INFO | jq -r '.MapPublicIpOnLaunch')
  
  echo "  AZ: $AVAILABILITY_ZONE"
  echo "  Available IPs: $AVAILABLE_IPS"
  echo "  Auto-assign Public IP: $MAP_PUBLIC_IP"
  
  # Check route table
  ROUTE_TABLE=$(aws ec2 describe-route-tables \
    --filters "Name=association.subnet-id,Values=$SUBNET" \
    --region $REGION \
    --profile $PROFILE \
    --query "RouteTables[0].Routes[*].{Destination:DestinationCidrBlock,Target:GatewayId}" \
    --output json)
    
  echo "  Routes:"
  echo $ROUTE_TABLE | jq .
  echo ""
done

echo ""
echo "7️⃣ Recent CloudWatch Logs:"
echo "-------------------------"
aws logs tail /ecs/jupyter \
  --region $REGION \
  --profile $PROFILE \
  --since 15m || echo "No recent logs (tasks may not be starting)"

echo ""
echo "🎯 COMMON FAILURE PATTERNS:"
echo "=========================="
echo ""
echo "❌ CannotPullContainerError:"
echo "   - Check ECR permissions in task execution role"
echo "   - Verify outbound internet/ECR access via NAT or public IP"
echo "   - Confirm image exists: 421777010850.dkr.ecr.us-gov-west-1.amazonaws.com/jupyter-base:latest"
echo ""
echo "❌ ResourcesNotAvailable:"
echo "   - Check available IP addresses in subnets"
echo "   - Verify CPU/memory limits aren't too high"
echo ""
echo "❌ CannotCreateContainerError:"
echo "   - Usually IAM/permissions issue with task execution role"
echo ""
echo "🔧 NEXT STEPS:"
echo "1. Review the service events above for specific error messages"
echo "2. Check stopped task details for container failure reasons"
echo "3. Verify ECR image accessibility"
echo "4. Ensure proper outbound connectivity for image pulls"
