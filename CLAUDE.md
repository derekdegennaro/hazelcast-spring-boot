# Hazelcast Spring Boot

A Spring Boot application with an embedded Hazelcast cluster, designed for local multi-node testing via Docker Compose.

## Architecture

Two Spring Boot instances run in the same Docker Compose network, each with an embedded Hazelcast member. They form a cluster via **TCP-IP discovery** (multicast disabled) using Docker service hostnames (`node1`, `node2`).

```
┌─────────────────────────────────────────┐
│          hazelcast-net (bridge)          │
│                                         │
│  ┌──────────────┐   ┌──────────────┐   │
│  │    node1     │   │    node2     │   │
│  │  :8080 HTTP  │◄──►  :8080 HTTP  │   │
│  │  :5701 HZ    │   │  :5701 HZ    │   │
│  └──────────────┘   └──────────────┘   │
│   (host: 8080)       (host: 8081)       │
└─────────────────────────────────────────┘
```

**Shared state**: A single `IMap<String, Object>` named `shared-data` is distributed across both members. Data written to either node is readable from the other.

## Project Structure

```
hazelcast-spring-boot/
├── pom.xml                          # Spring Boot 3.5.x + Hazelcast 5
├── Dockerfile                       # Multi-stage build (Maven builder → JRE runtime)
├── docker-compose.yml               # 2-node cluster definition
└── src/main/java/com/example/hazelcast/
    ├── HazelcastSpringBootApplication.java
    ├── config/
    │   └── HazelcastConfig.java     # TCP-IP discovery, reads HAZELCAST_MEMBERS env var
    └── controller/
        └── DataController.java      # REST API for distributed map operations
```

## Key Design Decisions

- **TCP-IP discovery** over multicast — more explicit and reliable in Docker bridge networks.
- **`HAZELCAST_MEMBERS` env var** drives member list at runtime; defaults to `127.0.0.1` for local runs outside Docker.
- **`@Bean` method named `hazelcastMemberConfig()`** (not `hazelcastConfig`) — avoids a Spring Boot 3.5 bean name collision with the `@Configuration` class itself.
- **Port `5701` fixed** (`portAutoIncrement=false`) so container hostnames resolve predictably.

## REST API

| Method   | Path                | Description                        |
|----------|---------------------|------------------------------------|
| `PUT`    | `/api/data/{key}`   | Store a value (JSON string body)   |
| `GET`    | `/api/data/{key}`   | Read a value                       |
| `GET`    | `/api/data`         | List all entries                   |
| `DELETE` | `/api/data/{key}`   | Remove a value                     |
| `GET`    | `/api/cluster`      | Cluster membership and local member|

Responses include `storedBy` / `respondedBy` fields showing which cluster member handled the request.

## Build

```bash
# Local build (requires Java 21 + Maven)
mvn package -DskipTests

# Docker image build only (native platform)
docker-compose build
```

## Building & Pushing Multi-Platform Images

ECS Fargate runs `linux/amd64`. If you are building on Apple Silicon (arm64) or any other
non-amd64 host, use `docker buildx` to cross-compile and push the correct platform.

```bash
# Authenticate to ECR first
ECR_REPO=$(cd terraform && terraform output -raw ecr_repository_url)
aws ecr get-login-password --region us-east-1 \
  | docker login --username AWS --password-stdin $ECR_REPO

# Build for amd64 only (required for ECS Fargate) and push in one step
docker buildx build --platform linux/amd64 \
  -t $ECR_REPO:latest --push .

# Build a multi-arch manifest (amd64 + arm64) — useful if you also run
# the image locally on Apple Silicon without emulation
docker buildx build --platform linux/amd64,linux/arm64 \
  -t $ECR_REPO:latest --push .
```

> **Why `--push` instead of `--load`?** `buildx` with multiple platforms cannot load
> into the local Docker daemon — it must go directly to a registry. For single-platform
> builds you can substitute `--load` to keep the image local instead of pushing.

## Run & Test with Docker Compose

```bash
# Start 2-node cluster (builds images if needed)
docker-compose up --build -d

# Verify both nodes formed a cluster (expect memberCount: 2)
curl http://localhost:8080/api/cluster
curl http://localhost:8081/api/cluster

# Write to node1, read from node2 — proves distributed map works
curl -X PUT http://localhost:8080/api/data/hello \
  -H 'Content-Type: application/json' \
  -d '"world"'

curl http://localhost:8081/api/data/hello

# Tear down
docker-compose down
```

## AWS Deployment (ECS Fargate)

Terraform code lives in `terraform/`. It creates:

| Resource | Purpose |
|---|---|
| ECR repository | Stores Docker images |
| VPC + subnets | 2 public (ALB) + 2 private (tasks) across 2 AZs |
| NAT Gateway | Outbound internet for tasks (ECR pulls, AWS API calls) |
| ALB | HTTP ingress, forwards port 80 → task port 8080 |
| ECS Cluster | Fargate capacity provider, Container Insights enabled |
| ECS Task Definition | Fargate, `awsvpc` network mode, 512 CPU / 1024 MB default |
| ECS Service | `desired_count = 2` replicas across private subnets |
| IAM roles | Execution role (ECR + CloudWatch); Task role (ECS/EC2 APIs for discovery) |
| CloudWatch Log Group | `/ecs/hazelcast-spring-boot`, 7-day retention |
| Security Groups | ALB → tasks on 8080; tasks ↔ tasks on 5701 (self-referencing rule) |

### Hazelcast Discovery on Fargate

Fargate tasks have dynamic IPs — the Docker Compose TCP-IP discovery with static hostnames does not work. Instead, the **`hazelcast-aws`** plugin is used, which calls the ECS API to enumerate all running tasks in the same cluster and connects to them on port 5701.

AWS ECS discovery is bundled into the core `hazelcast` jar since version 5.3 (this project uses 5.5.0 via the Spring Boot BOM). **No extra dependency is required.**

`HazelcastConfig` switches between discovery modes based on the `hazelcast.discovery.provider` property:

| Value | Used when | How set |
|---|---|---|
| `tcp-ip` (default) | Local / Docker Compose | `application.properties` default |
| `aws` | ECS Fargate | `HAZELCAST_DISCOVERY_PROVIDER=aws` env var in task definition |

The task definition also sets `HAZELCAST_AWS_REGION` which maps to `hazelcast.aws.region`.

### Deploy

```bash
cd terraform

# 1. Initialise and apply
terraform init
terraform apply

# 2. Push the image — must be linux/amd64 for Fargate (use buildx on Apple Silicon)
ECR_REPO=$(terraform output -raw ecr_repository_url)
aws ecr get-login-password --region us-east-1 \
  | docker login --username AWS --password-stdin $ECR_REPO
docker buildx build --platform linux/amd64 -t $ECR_REPO:latest --push ..

# 3. Force a new deployment to pull the fresh image
aws ecs update-service \
  --cluster hazelcast-spring-boot \
  --service hazelcast-spring-boot \
  --force-new-deployment

# 4. Verify the cluster via the ALB
ALB=$(terraform output -raw alb_dns_name)
curl http://$ALB/api/cluster
```

### Tear down

```bash
terraform destroy
```

## Dependencies

- **Spring Boot**: 3.5.x (check `pom.xml` for current patch version)
- **Hazelcast**: version managed by Spring Boot BOM (`com.hazelcast:hazelcast`)
- **Java**: 21
- **Maven**: 3.9+
- **Docker**: required for local multi-node testing and ECR image builds
- **Terraform**: >= 1.5, AWS provider ~> 5.0
