# fastapi-ecs-fargate
FastAPI app containerized and deployed to AWS ECS Fargate, provisioned with Terraform

## Arch
```
Internet
    | HTTP :80
    ▼
ALB (public) ──► Target Group ──► ECS Fargate Task (public IP, :8000 from ALB only)
                                      |   runs the FastAPI container
                                      |
                                      └──► pulls image from ECR
```

The task runs in the default VPC with a public IP, but its security group only allows inbound port 8000 from the ALB.

## Before you start
- Terraform 1.10 or newer, AWS CLI and Docker, with AWS credentials set up. The region is `us-east-1`.
- State bucket: change `bucket` in `provider.tf` to an S3 bucket you own. It must already exist.
- Image: Terraform does not create the ECR repository or the image. Push `fastapi-app:latest` first (below). `main.tf` looks up your AWS account ID, so the image URL needs no edit.

## Usage

Build and push the image:
```bash
ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
ECR=$ACCOUNT_ID.dkr.ecr.us-east-1.amazonaws.com

aws ecr create-repository --repository-name fastapi-app --region us-east-1
aws ecr get-login-password --region us-east-1 | docker login --username AWS --password-stdin $ECR
docker build --platform linux/amd64 -t $ECR/fastapi-app:latest .
docker push $ECR/fastapi-app:latest
```

Deploy:
```bash
terraform init
terraform apply
```

ALB URL is printed as a Terraform output (`alb-url`) after apply

Remove everything Terraform created (the ECR repository and state bucket stay):
```bash
terraform destroy
```
