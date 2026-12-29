# How to reference
#aws_lb_target_group . fastapi . arn/id
#└── type ──────────┘  └─name─┘  └attr┘

# current AWS account, used to build the ECR image URL (no account ID in code)
data "aws_caller_identity" "current" {}

data "aws_vpc" "default" {
  default = true
}

data "aws_subnets" "default" {
  filter {
    name   = "vpc-id"
    values = [data.aws_vpc.default.id]
  }
}

# sg1 : creating sg that allow the traffic from http/80 from anywhere 'inbound' rule to it
resource "aws_security_group" "alb" {
  name   = "fastapi-alb-sg"
  vpc_id = data.aws_vpc.default.id
}
# inbound rule
resource "aws_vpc_security_group_ingress_rule" "alb_http" {
  security_group_id = aws_security_group.alb.id
  cidr_ipv4         = "0.0.0.0/0"
  from_port         = 80
  to_port           = 80
  ip_protocol       = "tcp"

}

# outbound rule : allow the ALB to forward traffic/health checks to the tasks on 8000
resource "aws_vpc_security_group_egress_rule" "alb_to_task" {
  security_group_id            = aws_security_group.alb.id
  referenced_security_group_id = aws_security_group.task.id
  from_port                    = 8000
  to_port                      = 8000
  ip_protocol                  = "tcp"
}

# sg2 : create sg task that allow only the traffic from the sg1 

resource "aws_security_group" "task" {
  name   = "fastapi-task-sg"
  vpc_id = data.aws_vpc.default.id
}

resource "aws_vpc_security_group_ingress_rule" "task8000" {
  security_group_id            = aws_security_group.task.id
  referenced_security_group_id = aws_security_group.alb.id
  from_port                    = 8000
  to_port                      = 8000
  ip_protocol                  = "tcp"
}

#outbound rule
resource "aws_vpc_security_group_egress_rule" "task_out" {
  security_group_id = aws_security_group.task.id

  cidr_ipv4   = "0.0.0.0/0"
  ip_protocol = "-1"

}

resource "aws_iam_role" "ecs_execution" {
  name = "fastapi-ecs-execution-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Sid    = ""
        Principal = {
          Service = "ecs-tasks.amazonaws.com"
        }
      },
    ]
  })
}

resource "aws_iam_role_policy_attachment" "ecs_execution" {
  role       = aws_iam_role.ecs_execution.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonECSTaskExecutionRolePolicy"
}

# task definition 

resource "aws_ecs_task_definition" "fastapi" {
  family                   = "fastapi-task"
  requires_compatibilities = ["FARGATE"]
  network_mode             = "awsvpc"
  cpu                      = "256"
  memory                   = "512"
  execution_role_arn       = aws_iam_role.ecs_execution.arn

  container_definitions = jsonencode([
    {
      name      = "fastapi"
      image     = "${data.aws_caller_identity.current.account_id}.dkr.ecr.us-east-1.amazonaws.com/fastapi-app:latest"
      essential = true
      portMappings = [
        {
          containerPort = 8000
          protocol      = "tcp"
      }]
      logConfiguration = {
        logDriver = "awslogs"
        options = {
          "awslogs-group"         = "/ecs/fastapi-task"
          "awslogs-region"        = "us-east-1"
          "awslogs-stream-prefix" = "ecs"
        }
      }
    }
  ])
  depends_on = [aws_cloudwatch_log_group.fastapi]
}

# target group - ALB's list of healthy task IPs

resource "aws_lb_target_group" "fastapi" {
  name        = "fastapi-tg"
  port        = 8000
  protocol    = "HTTP"
  vpc_id      = data.aws_vpc.default.id
  target_type = "ip"

  health_check {
    path = "/"
  }
}
# bringing the ALB to life
resource "aws_lb" "fastapi" {
  name               = "fastapi-alb"
  internal           = false
  load_balancer_type = "application"
  security_groups    = [aws_security_group.alb.id]
  subnets            = data.aws_subnets.default.ids
}

resource "aws_lb_listener" "fastapi" {
  load_balancer_arn = aws_lb.fastapi.arn
  port              = "80"
  protocol          = "HTTP"

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.fastapi.arn

  }
}

resource "aws_ecs_cluster" "fastapi" {
  name = "fastapi-cluster"
}

resource "aws_ecs_service" "fastapi" {
  name            = "fastapi-service"
  cluster         = aws_ecs_cluster.fastapi.id
  task_definition = aws_ecs_task_definition.fastapi.arn
  desired_count   = 1 # run 1 task
  launch_type     = "FARGATE"

  network_configuration {
    subnets          = data.aws_subnets.default.ids
    security_groups  = [aws_security_group.task.id]
    assign_public_ip = true
  }

  load_balancer {
    container_name   = "fastapi" #must match the name in your task definition
    container_port   = 8000
    target_group_arn = aws_lb_target_group.fastapi.arn
  }

  depends_on = [aws_lb_listener.fastapi]

}


resource "aws_cloudwatch_log_group" "fastapi" {
  name              = "/ecs/fastapi-task"
  retention_in_days = 7
}
