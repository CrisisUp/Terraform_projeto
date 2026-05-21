#--------------------------------------------------------------------------------#
#        TERRAFORM PARA CRIAÇÃO DE UMA FUNDAÇÃO DE REDE NO AMBIENTE AWS          #
#--------------------------------------------------------------------------------#
provider "aws" {
  region = "us-east-1" # REGIÃO DE N. VIRGINIA
}

#VPC PRINCIPAL
resource "aws_vpc" "vpc_prod" {
  cidr_block           = "10.110.0.0/16"
  enable_dns_hostnames = true
  tags = {
    Name = "VPC de Produção"
  }
}

#SUB REDE PRIVADA A
resource "aws_subnet" "sub_int_prod_a" {
  vpc_id            = aws_vpc.vpc_prod.id
  cidr_block        = "10.110.1.0/24"
  availability_zone = "us-east-1a"
  tags = {
    Name = "sub_net_int_prod_a"
  }
}

#SUB REDE PRIVADA B
resource "aws_subnet" "sub_int_prod_b" {
  vpc_id            = aws_vpc.vpc_prod.id
  cidr_block        = "10.110.2.0/24"
  availability_zone = "us-east-1b"
  tags = {
    Name = "sub_net_int_prod_b"
  }
}

#SUB REDE PÚBLICA A (Corrigido a ordem para legibilidade)
resource "aws_subnet" "sub_ext_prod_a" {
  vpc_id            = aws_vpc.vpc_prod.id
  cidr_block        = "10.110.11.0/24"
  availability_zone = "us-east-1a"
  tags = {
    Name = "sub_net_ext_prod_a"
  }
}

#SUB REDE PÚBLICA B
resource "aws_subnet" "sub_ext_prod_b" {
  vpc_id            = aws_vpc.vpc_prod.id
  cidr_block        = "10.110.10.0/24"
  availability_zone = "us-east-1b"
  tags = {
    Name = "sub_net_ext_prod_b"
  }
}

#INTERNET GATEWAY
resource "aws_internet_gateway" "igw_prd" {
  vpc_id = aws_vpc.vpc_prod.id
  tags = {
    Name = "IGW_PRD"
  }
}

#NAT GATEWAY - IPs Elásticos (Corrigido: Adicionado domain = "vpc")
resource "aws_eip" "nat_gateway_eipa" {
  domain = "vpc"
  tags = {
    Name = "IP_ELÁSTICO_A"
  }
}

resource "aws_eip" "nat_gateway_eipb" {
  domain = "vpc"
  tags = {
    Name = "IP_ELÁSTICO_B"
  }
}

# NAT Gateways
resource "aws_nat_gateway" "nat_gtw_a" {
  allocation_id = aws_eip.nat_gateway_eipa.id
  subnet_id     = aws_subnet.sub_ext_prod_a.id
  tags = {
    Name = "NAT_GTW_A"
  }
}

resource "aws_nat_gateway" "nat_gtw_b" {
  allocation_id = aws_eip.nat_gateway_eipb.id
  subnet_id     = aws_subnet.sub_ext_prod_b.id
  tags = {
    Name = "NAT_GTW_B"
  }
}

# TABELAS DE ROTAS INTERNAS
resource "aws_route_table" "internal_route_table_a" {
  vpc_id = aws_vpc.vpc_prod.id
  tags = {
    Name = "tabela de roteamento interna_a"
  }
}

resource "aws_route_table" "internal_route_table_b" {
  vpc_id = aws_vpc.vpc_prod.id
  tags = {
    Name = "tabela de roteamento interna_b"
  }
}

# ASSOCIAÇÕES INTERNAS
resource "aws_route_table_association" "roteamento_interno_a" {
  subnet_id      = aws_subnet.sub_int_prod_a.id
  route_table_id = aws_route_table.internal_route_table_a.id
}

resource "aws_route_table_association" "roteamento_interno_b" {
  subnet_id      = aws_subnet.sub_int_prod_b.id
  route_table_id = aws_route_table.internal_route_table_b.id
}

# ROTAS DEFAULT INTERNAS (SAÍDA VIA NAT GW)
resource "aws_route" "rota_default_internal_sub_net_a" {
  route_table_id         = aws_route_table.internal_route_table_a.id
  destination_cidr_block = "0.0.0.0/0"
  nat_gateway_id         = aws_nat_gateway.nat_gtw_a.id
  depends_on             = [aws_nat_gateway.nat_gtw_a]
}

resource "aws_route" "rota_default_internal_sub_net_b" {
  route_table_id         = aws_route_table.internal_route_table_b.id
  destination_cidr_block = "0.0.0.0/0"
  nat_gateway_id         = aws_nat_gateway.nat_gtw_b.id
  depends_on             = [aws_nat_gateway.nat_gtw_b]
}

# TABELAS DE ROTAS EXTERNAS
resource "aws_route_table" "external_route_table_a" {
  vpc_id = aws_vpc.vpc_prod.id
  tags = {
    Name = "tabela de roteamento externa_a"
  }
}

resource "aws_route_table" "external_route_table_b" {
  vpc_id = aws_vpc.vpc_prod.id
  tags = {
    Name = "tabela de roteamento externa_b"
  }
}

# ASSOCIAÇÕES EXTERNAS
resource "aws_route_table_association" "roteamento_externo_a" {
  subnet_id      = aws_subnet.sub_ext_prod_a.id
  route_table_id = aws_route_table.external_route_table_a.id
}

resource "aws_route_table_association" "roteamento_externo_b" {
  subnet_id      = aws_subnet.sub_ext_prod_b.id
  route_table_id = aws_route_table.external_route_table_b.id
}

# ROTAS DEFAULT EXTERNAS (SAÍDA VIA IGW)
resource "aws_route" "rota_default_external_sub_net_a" {
  route_table_id         = aws_route_table.external_route_table_a.id
  destination_cidr_block = "0.0.0.0/0"
  gateway_id             = aws_internet_gateway.igw_prd.id
}

resource "aws_route" "rota_default_external_sub_net_b" {
  route_table_id         = aws_route_table.external_route_table_b.id
  destination_cidr_block = "0.0.0.0/0"
  gateway_id             = aws_internet_gateway.igw_prd.id
}

#-----------------------------------------------------------------------------------------------------------------------#
#                                 CRIAÇÃO DO LOAD BALANCER DENTRO DO AMBIENTE EC2                                       #
#-----------------------------------------------------------------------------------------------------------------------#

# SECURITY GROUP DO LOAD BALANCER (Corrigido: Adicionado bloco egress)
resource "aws_security_group" "internet_facing_sg" {
  name_prefix = "internet_facing_sg"
  vpc_id      = aws_vpc.vpc_prod.id

  ingress {
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1" # Libera todo o tráfego de saída para o ALB conversar com as instâncias
    cidr_blocks = ["0.0.0.0/0"]
  }
}

# APPLICATION LOAD BALANCER
resource "aws_lb" "internet-facing" {
  name               = "internet-facing"
  internal           = false
  load_balancer_type = "application"
  security_groups    = [aws_security_group.internet_facing_sg.id]

  enable_deletion_protection = false
  enable_http2               = true

  # Nota: Atributo cross_zone_load_balancing agora é true por padrão em ALBs, mas mantido para fins de documentação estrutural.
  
  subnets = [aws_subnet.sub_ext_prod_a.id, aws_subnet.sub_ext_prod_b.id]
}