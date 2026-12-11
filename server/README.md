# NestClean Remote Server (`nestclean-server`)

轻量、零外部数据库依赖的纯 Go 远程辅助服务端（单二进制 ~8 MB，内存 ~15 MB），严格遵守隐私红线：**客户端只发送公开 `bundle_id`，绝不上传照片、UDID 或个人文件**。

## 核心能力
1. **App 知识库 & 热更新清理攻略**（`POST /v1/apps/enrich`、`GET /v1/playbooks`）：
   - 合并可热更新的 `data/playbooks.json` 与带 24h 缓存的 Apple iTunes Lookup API；
   - 返回国区 App Store 在售/下架状态、线上最新版本、是否超过 1 年停更、开发者与精细清理攻略。
2. **商业化付费授权引擎（Ed25519 离线可验签）**：
   - `POST /v1/license/activate` / `verify` / `deactivate` + `GET /v1/license/public-key`；
   - 支持买断（`pro_lifetime`）、年付（`pro_yearly`）、试用（`trial_7d`），设备数限制与换机解绑，预留 `/v1/webhooks/payment`。
3. **版本发布检查**：`GET /v1/releases/latest`。

## 一键部署到远程 VPS
```bash
cd server
NESTCLEAN_ADMIN_TOKEN="你的强密钥" docker compose up -d --build
```

## 签发一枚激活码
```bash
# 方式 1：本地/容器内 CLI 签发
nestclean-server issue-key --data-dir ./state --plan pro_lifetime --email user@example.com --max-devices 2

# 方式 2：通过 Admin HTTP API 签发
curl -X POST https://your-domain.com/v1/admin/licenses/issue \
  -H "Authorization: Bearer 你的强密钥" \
  -H "Content-Type: application/json" \
  -d '{"plan":"pro_lifetime","email":"user@example.com","max_devices":2}'
```
