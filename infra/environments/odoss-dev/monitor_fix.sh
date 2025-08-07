#!/bin/bash
set -e

REGION="us-gov-west-1"
PROFILE="odoss-dev"
CLUSTER="dev-ecs-cluster"
SERVICE="jupyter-service"
ALB_URL="http://jupyter-alb-1773194837.us-gov-west-1.elb.amazonaws.com"

echo "🔍 Monitoring ECS Service Recovery"
echo "================================="

for i in {1..10}; do
  echo ""
  echo "Check #$i ($(date))"
  echo "-------------------"
  
  # Check service status
  SERVICE_STATUS=$(aws ecs describe-services \
    --cluster $CLUSTER \
    --services $SERVICE \
    --region $REGION \
    --profile $PROFILE \
    --query "services[0].{RunningCount:runningCount,PendingCount:pendingCount,DesiredCount:desiredCount}" \
    --output json)
  
  echo "ECS Status: $SERVICE_STATUS"
  
  # Get task details
  TASK_ARN=$(aws ecs list-tasks \
    --cluster $CLUSTER \
    --service-name $SERVICE \
    --region $REGION \
    --profile $PROFILE \
    --query "taskArns[0]" \
    --output text)
  
  if [[ "$TASK_ARN" != "None" && -n "$TASK_ARN" ]]; then
    echo "Task ARN: $TASK_ARN"
    
    # Get task status
    TASK_STATUS=$(aws ecs describe-tasks \
      --cluster $CLUSTER \
      --tasks $TASK_ARN \
      --region $REGION \
      --profile $PROFILE \
      --query "tasks[0].{Status: lastStatus, StopReason: stoppedReason}" \
      --output json)
    
    echo "Task Status: $TASK_STATUS"
  fi
  
  # Test ALB
  HTTP_STATUS=$(curl -o /dev/null -s -w "%{http_code}\n" --connect-timeout 5 $ALB_URL || echo "FAIL")
  echo "ALB Status: $HTTP_STATUS"
  
  # Check target health
  TARGET_HEALTH=$(aws elbv2 describe-target-health \
    --target-group-arn arn:aws-us-gov:elasticloadbalancing:us-gov-west-1:421777010850:targetgroup/jupyter-tg/b233cac52f277133 \
    --region $REGION \
    --profile $PROFILE \
    --query "TargetHealthDescriptions[0].{Health:TargetHealth.State,Reason:TargetHealth.Reason}" \
    --output json)
  
  echo "Target Health: $TARGET_HEALTH"
  
  if [[ "$HTTP_STATUS" =~ ^(200|302)$ ]]; then
    echo "🎉 SUCCESS! Jupyter is accessible at $ALB_URL"
    break
  fi
  
  if [ $i -eq 10 ]; then
    echo "❌ Fix did not resolve issue after 10 attempts"
    echo ""
    echo "Checking CloudWatch logs for errors:"
    aws logs tail /ecs/jupyter --region $REGION --profile $PROFILE --since 5m
  fi
  
  sleep 30
done