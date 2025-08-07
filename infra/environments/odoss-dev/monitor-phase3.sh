#!/bin/bash
set -e

REGION="us-gov-west-1"
PROFILE="odoss-dev"
CLUSTER="dev-ecs-cluster"
SERVICE="jupyter-service"
ALB_URL="http://jupyter-alb-1773194837.us-gov-west-1.elb.amazonaws.com"

echo "🔍 Monitoring ECS Service After Phase 3 Fix"
echo "==========================================="
echo "Private route tables created and S3 endpoint updated"
echo ""

for i in {1..20}; do
  echo ""
  echo "Check #$i ($(date +"%H:%M:%S"))"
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
  
  # Get latest task
  TASK_ARN=$(aws ecs list-tasks \
    --cluster $CLUSTER \
    --service-name $SERVICE \
    --region $REGION \
    --profile $PROFILE \
    --query "taskArns[0]" \
    --output text)
  
  if [[ "$TASK_ARN" != "None" && -n "$TASK_ARN" ]]; then
    # Get task details
    TASK_DETAILS=$(aws ecs describe-tasks \
      --cluster $CLUSTER \
      --tasks $TASK_ARN \
      --region $REGION \
      --profile $PROFILE \
      --query "tasks[0].{Status:lastStatus,StopReason:stoppedReason,StartedAt:startedAt}" \
      --output json)
    
    echo "Task Details: $TASK_DETAILS"
    
    # Check if task failed
    STOP_REASON=$(echo $TASK_DETAILS | jq -r '.StopReason')
    if [[ "$STOP_REASON" != "null" && -n "$STOP_REASON" ]]; then
      echo "⚠️  Task Failed: $STOP_REASON"
      
      # Get container stop reason
      CONTAINER_REASON=$(aws ecs describe-tasks \
        --cluster $CLUSTER \
        --tasks $TASK_ARN \
        --region $REGION \
        --profile $PROFILE \
        --query "tasks[0].containers[0].reason" \
        --output text)
      
      if [[ "$CONTAINER_REASON" != "None" ]]; then
        echo "Container Error: $CONTAINER_REASON"
      fi
    fi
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
    --output json 2>/dev/null || echo "{}")
  
  if [[ -n "$TARGET_HEALTH" && "$TARGET_HEALTH" != "{}" ]]; then
    echo "Target Health: $TARGET_HEALTH"
  fi
  
  # Check if service is healthy
  RUNNING_COUNT=$(echo $SERVICE_STATUS | jq -r '.RunningCount')
  if [[ "$RUNNING_COUNT" -eq 1 ]] && [[ "$HTTP_STATUS" =~ ^(200|302)$ ]]; then
    echo ""
    echo "🎉 SUCCESS! Jupyter is accessible at $ALB_URL"
    echo "Phase 3 fix has resolved the issue!"
    break
  fi
  
  if [ $i -eq 20 ]; then
    echo ""
    echo "❌ Service still not healthy after Phase 3 fix"
    echo ""
    echo "Checking CloudWatch logs for errors:"
    aws logs tail /ecs/jupyter --region $REGION --profile $PROFILE --since 5m || true
  fi
  
  sleep 30
done

echo ""
echo "Monitoring complete."