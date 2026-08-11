---
tags:
  - dev/docker
  - dev/tools
---

# 临时 Docker 服务命令

## 启动 PostgreSQL

pwsh命令：

```pwsh
docker run -d `
  --name postgres `
  --restart unless-stopped `
  -e POSTGRES_USER=root `
  -e POSTGRES_PASSWORD="${PG_PASSWORD}" `
  -e POSTGRES_DB=postgres `
  -p 5432:5432 `
  -v postgres_data:/var/lib/postgresql/data `
  postgres:16
```

bash命令：

```bash
docker run -d \
  --name postgres \
  --restart unless-stopped \
  -e POSTGRES_USER=postgres \
  -e POSTGRES_PASSWORD="${PG_PASSWORD}" \
  -e POSTGRES_DB=mydb \
  -p 5432:5432 \
  -v postgres_data:/var/lib/postgresql/data \
  postgres:16
```

## 启动 MySQL

bash命令：

```bash
docker run -d \
  --name mysql \
  --restart unless-stopped \
  -e MYSQL_ROOT_PASSWORD="${MYSQL_ROOT_PASSWORD}" \
  -p 3306:3306 \
  -v mysql_data:/var/lib/mysql \
  mysql:8.4
```

pwsh命令：

```pwsh
docker run -d `
  --name mysql `
  --restart unless-stopped `
  -e MYSQL_ROOT_PASSWORD="${MYSQL_ROOT_PASSWORD}" `
  -p 3306:3306 `
  -v mysql_data:/var/lib/mysql `
  mysql:8.4
```