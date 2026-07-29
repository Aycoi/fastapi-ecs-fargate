# fastapi-ecs-fargate
FastAPI app containerized and deployed to AWS ECS Fargate, provisioned with Terraform  

## Arch 
    Internet
        | HTTP :80
        ▼
    ALB (public) ──► Target Group ──► ECS Fargate Task "private"
        |                                           | :8000
        |                               FastAPI container 
        ▼
    pulls image from ECR


## Usage 

terraform init 
terraform apply 
terraform destroy 

ALB URL is printed as a Terraform output after apply