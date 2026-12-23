data "aws_ami" "selected" {
  most_recent = true
  owners      = ["amazon", "099720109477"] # Amazon + Canonical (Ubuntu)

  filter {
    name = "name"
    values = [
      var.os == "amazon-linux-2023" ? "al2023-ami-*-x86_64" :
      var.os == "ubuntu-24.04" ? "ubuntu/images/hvm-ssd-gp3/ubuntu-noble-24.04-amd64-server-*" :
      "ubuntu/images/hvm-ssd/ubuntu-jammy-22.04-amd64-server-*"
    ]
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }
}

resource "aws_security_group" "this" {
  name        = "${var.name}-sg"
  description = "SG para ${var.name} (issue #${var.issue_number})"
  vpc_id      = var.vpc_id

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
    description = "Saida irrestrita"
  }

  tags = {
    Name        = "${var.name}-sg"
    Environment = var.environment
    RequestedBy = var.requested_by
    IssueNumber = tostring(var.issue_number)
  }
}

resource "aws_instance" "this" {
  ami                         = data.aws_ami.selected.id
  instance_type               = var.instance_type
  subnet_id                   = var.subnet_id
  vpc_security_group_ids      = [aws_security_group.this.id]
  associate_public_ip_address = var.assign_public_ip
  key_name                    = var.key_pair != "" ? var.key_pair : null

  metadata_options {
    http_tokens = "required" # IMDSv2 obrigatório
  }

  root_block_device {
    volume_type           = "gp3"
    volume_size           = 20
    encrypted             = true
    delete_on_termination = true
  }

  tags = {
    Name        = var.name
    Environment = var.environment
    RequestedBy = var.requested_by
    IssueNumber = tostring(var.issue_number)
  }
}
