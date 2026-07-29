output "alb-url" {
  value = "http://${aws_lb.fastapi.dns_name}"
}