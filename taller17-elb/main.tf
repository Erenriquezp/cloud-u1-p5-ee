provider "aws" {
  region = "aws-east-1"
}

// Crear el security group EC2

resource "aws_security_group" "mi-sg-ec2" {
  name        = "mi-security-group-terraform-efs-instancias" # Nombre
  description = "Security Group para mi instancia Terraform"
  vpc_id      = "vpc-0a144b21b34dcee32"
}

// Crear el security group ELB

resource "aws_security_group" "mi-sg-elb" {
  name        = "mi-security-group-terraform-elb" # Nombre
  description = "Security Group para mi elb Terraform"
  vpc_id      = "vpc-0a144b21b34dcee32"
}
