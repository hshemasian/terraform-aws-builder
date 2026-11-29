variable "vpc_id" {
  description = "The ID of the VPC where the security group will be created"
  type        = string
}


variable "instance_type" {
  description = "EC2 Instance type"
  type        = string
}


variable "ami_id" {
  description = "EC2 Instance type ami id"
  type        = string
}


variable "instance_name" {
  description = "Name tag for the EC2 instance"
  type        = string
}


variable "public_subnet_id" {
  description = "The ID of the public subnet where the EC2 instance will launch"
  type        = string
}

variable "my_ip_cidr" {
  description = "Your public IP in CIDR form, e.g. 203.0.113.10/32"
  type        = string
  default     = "0.0.0.0/0"
}