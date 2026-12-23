variable "order_file" {
  description = "Caminho para o JSON do pedido (relativo à raiz do repo)"
  type        = string
}

variable "aws_region" {
  description = "Região AWS padrão"
  type        = string
  default     = "us-east-1"
}
