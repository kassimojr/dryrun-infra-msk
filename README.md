# dryrun-infra-msk

Terraform do cluster Kafka gerenciado (Amazon MSK) e do tópico `transactions.processed`
para o dry-run "Processamento Lote EKS + MSK (versão SQS)".

Contratos compartilhados: ver `docs/CONTRACTS.md` no repo `dryrun-infra-core`.

## O que este repo cria

- **Cluster MSK provisioned `dryrun-msk`**
  - Kafka `3.6.0`, 2 brokers (1 por AZ, nas duas primeiras subnets privadas do core)
  - `kafka.t3.small` com EBS de 100 GB por broker — dimensionamento de **demo/custo**;
    em produção usaríamos `kafka.m5.large` ou maior, 3+ brokers e storage autoscaling
  - Criptografia in-transit **TLS obrigatória** (`client_broker = "TLS"`, plaintext desabilitado)
    e sem acesso público (brokers apenas em subnets privadas da VPC)
  - Autenticação **IAM (SASL/IAM)** habilitada; acesso não autenticado desabilitado
- **Configuration do cluster** (`aws_msk_configuration`):
  - `auto.create.topics.enable=false`
  - `log.retention.hours=72`
  - `default.replication.factor=2`, `min.insync.replicas=1`
- **Security group `dryrun-msk`**: portas Kafka (9098 SASL/IAM e 9094 TLS) liberadas
  **apenas para o CIDR da VPC** do `dryrun-infra-core`
- **Job Kubernetes** (`k8s/create-topic-job.yaml`) que cria o tópico
  `transactions.processed` (6 partições, replication factor 2) — ver abaixo

### Dependências (remote state)

Lê os outputs do `dryrun-infra-core` via `terraform_remote_state`
(key `dryrun-infra-core/terraform.tfstate`): `vpc_id`, `vpc_cidr_block`,
`private_subnet_ids`.

### Outputs

| Output | Descrição |
|---|---|
| `cluster_arn` | ARN do cluster MSK |
| `bootstrap_brokers_sasl_iam` | Endpoints bootstrap SASL/IAM (porta 9098) |
| `cluster_security_group_id` | Security group do cluster |

## Runbook de apply

Pré-requisitos: `dryrun-infra-core` já aplicado; bucket de estado
`dryrun-terraform-state-<account_id>` e tabela `dryrun-terraform-lock` criados
(bootstrap documentado no `dryrun-infra-core`).

```bash
cd terraform

ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)

terraform init -backend-config="bucket=dryrun-terraform-state-${ACCOUNT_ID}"

terraform plan  -var "state_bucket=dryrun-terraform-state-${ACCOUNT_ID}"
terraform apply -var "state_bucket=dryrun-terraform-state-${ACCOUNT_ID}"
```

> A criação do cluster MSK leva ~30–40 minutos.

## Criação do tópico `transactions.processed`

O provider AWS não cria tópicos Kafka. Optamos por um **Job Kubernetes**
(`k8s/create-topic-job.yaml`) por ser a opção mais simples no contexto da solução:
o EKS já roda dentro da VPC (os brokers não são acessíveis de fora) e a service
account `processor` já tem IRSA com acesso IAM ao MSK — sem necessidade de bastion,
VPN ou credenciais locais.

O Job usa a imagem oficial `apache/kafka`, baixa a lib `aws-msk-iam-auth`
(callback handler do SASL/IAM) e roda `kafka-topics.sh --create --if-not-exists`,
o que o torna idempotente (pode ser reaplicado).

```bash
# Após o apply deste repo e do dryrun-infra-eks (namespace dryrun + SA processor):
BROKERS=$(terraform -chdir=terraform output -raw bootstrap_brokers_sasl_iam)
sed "s|\${BOOTSTRAP_BROKERS_SASL_IAM}|$BROKERS|" k8s/create-topic-job.yaml | kubectl apply -f -

kubectl -n dryrun logs -f job/create-topic-transactions-processed
```

> A role IRSA usada pelo Job precisa de permissões de admin no cluster
> (`kafka-cluster:Connect`, `kafka-cluster:CreateTopic`, `kafka-cluster:DescribeTopic`)
> — definidas no repo `dryrun-app-processor` (pasta `infra/`).

## CI

`.github/workflows/ci.yml`: `terraform fmt -check` → `terraform init -backend=false`
→ `terraform validate`. Sem credenciais AWS (não roda `plan`/`apply`).
