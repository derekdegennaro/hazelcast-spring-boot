# Hazelcast Spring Boot

A Spring Boot application where the same Docker image runs as either a Hazelcast cluster **member** or a Hazelcast **client**, controlled by the `HAZELCAST_MODE` environment variable.

## Architecture

Four services (2 members, 2 clients) run in the same Docker Compose network. Members form a Hazelcast cluster; clients connect to the cluster and serve the REST API.

```
┌──────────────────────────────────────────────────────┐
│                hazelcast-net (bridge)                 │
│                                                       │
│  ┌─────────────┐  ┌─────────────┐                   │
│  │   member1   │◄─►   member2   │  Hazelcast cluster │
│  │  :5701 HZ   │  │  :5701 HZ   │  (no host ports)  │
│  └──────┬──────┘  └──────┬──────┘                   │
│         │  cluster data   │                          │
│  ┌──────┴──────┐  ┌──────┴──────┐                   │
│  │   client1   │  │   client2   │  REST API clients  │
│  │  :8080 HTTP │  │  :8080 HTTP │                    │
│  └─────────────┘  └─────────────┘                    │
│   (host: 8080)     (host: 8081)                       │
└──────────────────────────────────────────────────────┘
```

**Shared state**: A single `IMap<String, Object>` named `shared-data` is distributed across the member cluster. Clients read and write to it transparently — data written via `client1` is readable from `client2`.

## Project Structure

```
hazelcast-spring-boot/
├── pom.xml                          # Spring Boot 3.5.x + Hazelcast 5
├── Dockerfile                       # Multi-stage build (Maven builder → JRE runtime)
├── docker-compose.yml               # 4-service setup: 2 members + 2 clients
└── src/main/java/com/example/hazelcast/
    ├── HazelcastSpringBootApplication.java
    ├── config/
    │   └── HazelcastConfig.java     # Conditional member/client config via HAZELCAST_MODE
    └── controller/
        └── DataController.java      # REST API for distributed map operations
```

## Key Design Decisions

- **Single image, two roles**: `HAZELCAST_MODE=member` (default) starts an embedded Hazelcast member; `HAZELCAST_MODE=client` connects as a Hazelcast client. Spring Boot's `@ConditionalOnProperty` gates the two `HazelcastConfig` inner classes.
- **TCP-IP discovery** over multicast — more explicit and reliable in Docker bridge networks. `HAZELCAST_MEMBERS` drives both the member peer list (member mode) and the connection address list (client mode).
- **AWS ECS discovery**: On Fargate, members use the built-in `hazelcast-aws` ECS discovery. Clients also use ECS discovery, but filter to the member ECS service via `service-name` so they connect only to members, not other clients.
- **Port `5701` fixed** (`portAutoIncrement=false`) so container hostnames resolve predictably.
- **`@Bean` method named `hazelcastMemberConfig()`** (not `hazelcastConfig`) — avoids a Spring Boot 3.5 bean name collision with the `@Configuration` class itself.

## REST API

| Method   | Path                | Description                        |
|----------|---------------------|------------------------------------|
| `PUT`    | `/api/data/{key}`   | Store a value (JSON string body)   |
| `GET`    | `/api/data/{key}`   | Read a value                       |
| `GET`    | `/api/data`         | List all entries                   |
| `DELETE` | `/api/data/{key}`   | Remove a value                     |
| `GET`    | `/api/cluster`      | Cluster membership info            |

In member mode, responses include `localMember` (the member's address). In client mode, responses include `clientId` (the client's UUID) instead.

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
# Start 4-service cluster (builds images if needed)
docker-compose up --build -d

# Verify member cluster formed (exec — members have no host ports)
docker compose exec member1 curl -sf http://localhost:8080/api/cluster

# Verify clients connected (expect clientId, memberCount: 2)
curl http://localhost:8080/api/cluster   # client1
curl http://localhost:8081/api/cluster   # client2

# Write via client1, read via client2 — proves distributed map works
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
| ALB | HTTP ingress, forwards port 80 → client tasks on port 8080 |
| ECS Cluster | Fargate capacity provider, Container Insights enabled |
| ECS Member Task Definition | `HAZELCAST_MODE=member`, port 5701 only |
| ECS Client Task Definition | `HAZELCAST_MODE=client`, port 8080 only |
| ECS Member Service | 2 replicas, `ecs_members` security group, no ALB |
| ECS Client Service | 2 replicas, `ecs_clients` security group, behind ALB |
| IAM roles | Execution role (ECR + CloudWatch); Task role (ECS/EC2 APIs for discovery) |
| CloudWatch Log Group | `/ecs/hazelcast-spring-boot`, stream prefixes `ecs-member` / `ecs-client` |
| Security Groups | ALB → clients on 8080; members ↔ members on 5701; clients → members on 5701 |

### Hazelcast Discovery on Fargate

Fargate tasks have dynamic IPs — TCP-IP discovery with static hostnames does not work.

- **Members** use the built-in `hazelcast-aws` ECS discovery to find each other.
- **Clients** also use `hazelcast-aws` discovery, but filter to the member ECS service via the `service-name` property (`HAZELCAST_AWS_MEMBER_SERVICE_NAME`) so they connect only to member tasks, never to other clients.

AWS ECS discovery is bundled into `com.hazelcast:hazelcast` since version 5.3. **No extra dependency is required.**

`HazelcastConfig` switches between modes using two `@ConditionalOnProperty` inner classes:

| `HAZELCAST_MODE` | `HAZELCAST_DISCOVERY_PROVIDER` | Behavior |
|---|---|---|
| `member` (default) | `tcp-ip` (default) | Embedded member, static peer list |
| `member` | `aws` | Embedded member, ECS discovery |
| `client` | `tcp-ip` | Client connecting to static addresses |
| `client` | `aws` | Client connecting via ECS discovery (filtered to member service) |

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

# 3. Force new deployments — members first, then clients
CLUSTER=$(terraform output -raw ecs_cluster_name)
aws ecs update-service --cluster $CLUSTER \
  --service $(terraform output -raw ecs_member_service_name) --force-new-deployment
aws ecs wait services-stable --cluster $CLUSTER \
  --services $(terraform output -raw ecs_member_service_name)
aws ecs update-service --cluster $CLUSTER \
  --service $(terraform output -raw ecs_client_service_name) --force-new-deployment

# 4. Verify the cluster via the ALB (routes to clients)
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
