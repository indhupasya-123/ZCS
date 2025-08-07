#!/bin/bash

# Jupyter ALB 504 Error Diagnostic and Fix Script
set -e

REGION="us-gov-west-1"
PROFILE="odoss-dev"
CLUSTER="dev-ecs-cluster"
SERVICE="jupyter-service"

echo "🔍 Diagnosing Jupyter ALB 504 Gateway Timeout"
echo "=============================================="

echo ""
echo "1️⃣ Checking ECS Service Status..."
SERVICE_STATUS=$(aws ecs describe-services \
  --cluster $CLUSTER \
  --services $SERVICE \
  --region $REGION \
  --profile $PROFILE \
  --query "services[0]" 2>/dev/null || echo "null")

if [ "$SERVICE_STATUS" = "null" ]; then
  echo "❌ ECS service not found!"
  exit 1
fi

RUNNING_COUNT=$(echo $SERVICE_STATUS | jq -r '.runningCount')
DESIRED_COUNT=$(echo $SERVICE_STATUS | jq -r '.desiredCount')
PENDING_COUNT=$(echo $SERVICE_STATUS | jq -r '.pendingCount')

echo "✅ Service Status: Running=$RUNNING_COUNT, Desired=$DESIRED_COUNT, Pending=$PENDING_COUNT"

echo ""
echo "2️⃣ Checking ECS Tasks..."
TASK_ARNS=$(aws ecs list-tasks \
  --cluster $CLUSTER \
  --region $REGION \
  --profile $PROFILE \
  --query "taskArns" \
  --output json)

if [ "$TASK_ARNS" = "[]" ]; then
  echo "❌ No ECS tasks running! This explains the 504 error."
  echo "🔧 Starting new deployment..."
  
  aws ecs update-service \
    --cluster $CLUSTER \
    --service $SERVICE \
    --force-new-deployment \
    --region $REGION \
    --profile $PROFILE
    
  echo "✅ New deployment started. Wait 2-3 minutes and test again."
  exit 0
fi

# Get task details
TASK_ARN=$(echo $TASK_ARNS | jq -r '.[0]')
echo "✅ Found task: $TASK_ARN"

TASK_DETAILS=$(aws ecs describe-tasks \
  --cluster $CLUSTER \
  --tasks $TASK_ARN \
  --region $REGION \
  --profile $PROFILE \
  --query "tasks[0]")

LAST_STATUS=$(echo $TASK_DETAILS | jq -r '.lastStatus')
DESIRED_STATUS=$(echo $TASK_DETAILS | jq -r '.desiredStatus')
HEALTH_STATUS=$(echo $TASK_DETAILS | jq -r '.healthStatus // "UNKNOWN"')

echo "Task Status: $LAST_STATUS (desired: $DESIRED_STATUS, health: $HEALTH_STATUS)"

if [ "$LAST_STATUS" != "RUNNING" ]; then
  echo "❌ Task is not RUNNING. Status: $LAST_STATUS"
  STOPPED_REASON=$(echo $TASK_DETAILS | jq -r '.stoppedReason // "Not stopped"')
  echo "Stopped reason: $STOPPED_REASON"
fi

echo ""
echo "3️⃣ Checking Target Group Health..."
TG_ARN=$(aws elbv2 describe-target-groups \
  --region $REGION \
  --profile $PROFILE \
  --query "TargetGroups[?contains(TargetGroupName, 'jupyter')].TargetGroupArn" \
  --output text)

if [ -z "$TG_ARN" ] || [ "$TG_ARN" = "None" ]; then
  echo "❌ No target group found!"
  exit 1
fi

echo "Target Group: $TG_ARN"

TARGET_HEALTH=$(aws elbv2 describe-target-health \
  --target-group-arn $TG_ARN \
  --region $REGION \
  --profile $PROFILE)

echo "Target Health Status:"
echo $TARGET_HEALTH | jq -r '.TargetHealthDescriptions[] | "Target: \(.Target.Id):\(.Target.Port) - Health: \(.TargetHealth.State) - Reason: \(.TargetHealth.Reason // "N/A")"'

# Check if any targets are healthy
HEALTHY_TARGETS=$(echo $TARGET_HEALTH | jq -r '.TargetHealthDescriptions[] | select(.TargetHealth.State == "healthy") | .Target.Id' | wc -l)

if [ "$HEALTHY_TARGETS" -eq 0 ]; then
  echo "❌ No healthy targets! This is why you're getting 504 errors."
  
  echo ""
  echo "4️⃣ Checking Target Group Configuration..."
  TG_CONFIG=$(aws elbv2 describe-target-groups \
    --target-group-arns $TG_ARN \
    --region $REGION \
    --profile $PROFILE \
    --query "TargetGroups[0]")
    
  HEALTH_CHECK_PATH=$(echo $TG_CONFIG | jq -r '.HealthCheckPath')
  HEALTH_CHECK_PORT=$(echo $TG_CONFIG | jq -r '.HealthCheckPort')
  HEALTH_CHECK_PROTOCOL=$(echo $TG_CONFIG | jq -r '.HealthCheckProtocol')
  HEALTH_CHECK_INTERVAL=$(echo $TG_CONFIG | jq -r '.HealthCheckIntervalSeconds')
  HEALTH_CHECK_TIMEOUT=$(echo $TG_CONFIG | jq -r '.HealthCheckTimeoutSeconds')
  
  echo "Health Check Configuration:"
  echo "  Path: $HEALTH_CHECK_PATH"
  echo "  Port: $HEALTH_CHECK_PORT"
  echo "  Protocol: $HEALTH_CHECK_PROTOCOL"
  echo "  Interval: ${HEALTH_CHECK_INTERVAL}s"
  echo "  Timeout: ${HEALTH_CHECK_TIMEOUT}s"
  
  # Jupyter typically responds on / but might redirect
  if [ "$HEALTH_CHECK_PATH" != "/" ]; then
    echo "⚠️  Health check path might need to be '/'"
  fi
  
  if [ "$HEALTH_CHECK_PORT" != "8888" ] && [ "$HEALTH_CHECK_PORT" != "traffic-port" ]; then
    echo "⚠️  Health check port should be 8888 or 'traffic-port'"
  fi
fi

echo ""
echo "5️⃣ Checking Security Groups..."
# Get the ECS task ENI
TASK_ENI=$(echo $TASK_DETAILS | jq -r '.attachments[0].details[] | select(.name == "networkInterfaceId") | .value')

if [ -n "$TASK_ENI" ] && [ "$TASK_ENI" != "null" ]; then
  echo "Task ENI: $TASK_ENI"
  
  # Get security groups
  SG_IDS=$(aws ec2 describe-network-interfaces \
    --network-interface-ids $TASK_ENI \
    --region $REGION \
    --profile $PROFILE \
    --query "NetworkInterfaces[0].Groups[].GroupId" \
    --output text)
    
  echo "ECS Task Security Groups: $SG_IDS"
  
  for SG_ID in $SG_IDS; do
    echo "Security Group $SG_ID inbound rules:"
    aws ec2 describe-security-groups \
      --group-ids $SG_ID \
      --region $REGION \
      --profile $PROFILE \
      --query "SecurityGroups[0].IpPermissions[*].{Protocol:IpProtocol,Port:FromPort,Source:IpRanges[0].CidrIp}" \
      --output table
  done
fi

echo ""
echo "6️⃣ Checking Recent Logs..."
echo "Recent CloudWatch logs:"
aws logs tail /ecs/jupyter \
  --region $REGION \
  --profile $PROFILE \
  --since 5m \
  --limit 20 || echo "No recent logs found"

echo ""
echo "🎯 DIAGNOSIS SUMMARY"
echo "==================="

if [ "$RUNNING_COUNT" -eq 0 ]; then
  echo "❌ ROOT CAUSE: No ECS tasks are running"
  echo "🔧 FIX: Force new deployment (already initiated above)"
elif [ "$HEALTHY_TARGETS" -eq 0 ]; then
  echo "❌ ROOT CAUSE: ECS tasks running but not healthy in target group"
  echo "🔧 POTENTIAL FIXES:"
  echo "   1. Adjust health check path to '/'"
  echo "   2. Increase health check timeout"
  echo "   3. Check security group allows port 8888"
  echo "   4. Verify Jupyter is starting correctly (check logs)"
else
  echo "✅ Tasks are running and healthy - investigate network connectivity"
fi

echo ""
echo "Next: Wait for any deployments to complete, then test the ALB URL again"
echo "URL: http://jupyter-alb-1773194837.us-gov-west-1.elb.amazonaws.com/"
