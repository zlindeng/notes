
### 启动 postgreSQL

pwsh命令：

```pwsh
docker run -d `
  --name postgres `
  --restart unless-stopped `
  -e POSTGRES_USER=root `
  -e POSTGRES_PASSWORD="root123!" `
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
  -e POSTGRES_PASSWORD=your_password \
  -e POSTGRES_DB=mydb \
  -p 5432:5432 \
  -v postgres_data:/var/lib/postgresql/data \
  postgres:16
```

