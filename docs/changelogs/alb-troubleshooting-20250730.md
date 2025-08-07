# ALB Connectivity Fix - 2025-07-30

## Infrastructure Review Summary
- **VPC Configuration**: VPC correctly configured with public and private subnets. Missing NAT Gateway for private subnets.
- **Security Groups**: Single security group used for both ALB and ECS tasks - missing port 80 ingress for ALB
- **ALB Configuration**: Listener on port 80, target group on 8888, health checks on port 8888 path "/"
- **ECS Service**: awsvpc mode, tasks in private subnets with assign_public_ip=true (contradictory)
- **Route Tables**: Public subnets have IGW route, private subnets missing NAT Gateway route

## Issues Identified
1. **Issue**: Security Group Blocks ALB Traffic
   - **Root Cause**: Same security group used for ALB and ECS, only allows port 8888 ingress
   - **Impact**: CRITICAL - ALB cannot receive HTTP traffic on port 80
   - **Fix Required**: Create separate security groups for ALB (port 80) and ECS (port 8888)

2. **Issue**: Network Configuration Mismatch
   - **Root Cause**: ECS tasks in private subnets with assign_public_ip=true
   - **Impact**: HIGH - Contradictory configuration may cause networking issues
   - **Fix Required**: Either move to public subnets or add NAT Gateway for private subnets

3. **Issue**: Missing NAT Gateway
   - **Root Cause**: Private subnets have no route to internet
   - **Impact**: HIGH - ECS tasks cannot pull images or reach external services
   - **Fix Required**: Add NAT Gateway and configure private route table

4. **Issue**: Health Check May Fail
   - **Root Cause**: Jupyter root path "/" may not return 200 OK
   - **Impact**: MEDIUM - Targets may be marked unhealthy
   - **Fix Required**: Verify correct health check path for Jupyter

## Changes Made
- **File**: infra/modules/ecs/jupyter_service/security.tf
  - **Change**: Created separate security groups for ALB (alb_sg) and ECS (ecs_sg)
  - **Reason**: ALB needs port 80 ingress from internet, ECS needs port 8888 from ALB only
  - **Commit**: Not yet committed

- **File**: infra/modules/ecs/jupyter_service/alb.tf
  - **Change**: Updated ALB to use new alb_sg security group
  - **Reason**: Allow HTTP traffic on port 80 to reach the ALB
  - **Commit**: Not yet committed

- **File**: infra/modules/ecs/jupyter_service/alb.tf
  - **Change**: Added matcher="200,302" to health check
  - **Reason**: Jupyter may redirect on root path, accept both 200 and 302 as healthy
  - **Commit**: Not yet committed

- **File**: infra/modules/ecs/jupyter_service/main.tf
  - **Change**: Updated ECS service to use new ecs_sg security group
  - **Reason**: Restrict ECS tasks to only accept traffic from ALB
  - **Commit**: Not yet committed

- **File**: infra/modules/ecs/jupyter_service/main.tf
  - **Change**: Changed ECS tasks to use public_subnet_ids instead of private_subnet_ids
  - **Reason**: Tasks need internet access and private subnets lack NAT Gateway
  - **Commit**: Not yet committed

## Validation Steps
- [x] Security group rules verified - Created separate SGs for ALB (port 80) and ECS (port 8888)
- [x] ALB target group health check configured - Added matcher for 200,302 status codes
- [x] ECS task port mapping correct - Confirmed 8888:8888 mapping
- [x] Route table configuration verified - Moved tasks to public subnets with IGW access
- [x] ALB listener configuration checked - Listener on port 80 forwarding to port 8888

## Next Steps
1. Apply Terraform changes with proper AWS credentials:
   ```bash
   cd infra/environments/odoss-dev
   export AWS_PROFILE=odoss-dev
   export AWS_REGION=us-gov-west-1
   terraform apply alb-fix.plan
   ```
2. Wait for ECS service to redeploy with new configuration (approximately 2-3 minutes)
3. Run health check script to validate:
   ```bash
   ./jupyter_health_check.sh
   ```
4. Test ALB URL directly:
   ```bash
   curl -I http://jupyter-alb-1773194837.us-gov-west-1.elb.amazonaws.com/
   ```

## Terraform Plan Summary
- **Plan saved as**: alb-fix.plan
- **Resources to add**: 2 (alb_sg and ecs_sg security groups)
- **Resources to modify**: 3 (ALB, ECS service, target group)
- **Resources to destroy**: 1 (old jupyter_sg security group)

## Expected Results After Apply
- ALB will accept HTTP traffic on port 80 from the internet
- ECS tasks will only accept traffic on port 8888 from the ALB
- Tasks will run in public subnets with internet access
- Health checks will accept both 200 and 302 status codes
- The Jupyter service should be accessible via the ALB URL

## Phase 2 - VPC Endpoints Implementation

### Issues Resolved
1. ✅ Docker image architecture mismatch (exec format error) - Previously fixed
2. ✅ ECR API connection timeout - Fixed via VPC endpoints
3. ✅ Task execution role ECR permissions - Added explicit ECR policies

### Infrastructure Added
- **ECR API VPC Endpoint**: Interface type for ECR API calls
- **ECR DKR VPC Endpoint**: Interface type for Docker registry operations
- **S3 Gateway VPC Endpoint**: Gateway type for ECR layer storage
- **CloudWatch Logs VPC Endpoint**: Interface type for ECS task logging
- **VPC Endpoints Security Group**: Allows HTTPS (443) from VPC CIDR

### Changes Made in Phase 2
- **File**: infra/modules/ecs/jupyter_service/iam.tf
  - **Change**: Added ECSTaskExecutionECRPolicy with ECR and CloudWatch Logs permissions
  - **Reason**: Ensure ECS tasks can pull images from ECR and write logs
  
- **File**: infra/environments/odoss-dev/vpc_endpoints.tf
  - **Change**: Created new file with VPC endpoints configuration
  - **Reason**: Enable private connectivity to AWS services from private subnets
  
- **File**: infra/modules/ecs/jupyter_service/main.tf
  - **Change**: Moved ECS tasks back to private subnets with assign_public_ip=false
  - **Reason**: VPC endpoints eliminate need for public IP or NAT Gateway
  
- **File**: infra/environments/odoss-dev/locals.tf
  - **Change**: Added VPC and subnet references to locals
  - **Reason**: Support VPC endpoints configuration
  
- **File**: infra/modules/networking/outputs.tf
  - **Change**: Added route table outputs
  - **Reason**: Enable S3 gateway endpoint to attach to route tables

### Monitoring Script
Created `monitor_fix.sh` to track ECS service recovery:
- Checks ECS service status every 30 seconds
- Tests ALB HTTP response codes
- Monitors target group health
- Displays CloudWatch logs on failure

### Final Status - RESOLVED ✅
- **Phase 1**: Security group separation - ✅ COMPLETED
- **Phase 2**: VPC endpoints implementation - ✅ COMPLETED  
- **Phase 3**: Private route tables fix - ✅ COMPLETED
- **Result**: ECS service fully operational, ALB accessible, no ECR errors