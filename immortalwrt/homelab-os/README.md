# HomeLab OS 本地 OpenWrt 包

这个包把 [HomeLab OS](https://github.com/imetn/homelab-os) 的完整控制台放进 DHD
固件：静态 `homelab-agent`、Web 资源、三个 procd 脚本、LuCI 入口、内网 HTTPS
反向代理和升级保留清单。包不携带
任何站点的 `site.json`、`auth.json`、`agent.env`、代理密钥或历史数据库；刷入后
仍然需要按实际网络完成首次配置，控制台不会仅凭刷机就自动开放。

## 构建前生成载荷

OpenWrt 主构建使用预构建静态二进制，不在 OpenWrt 包内再引入一套 Go 编译流程。
在仓库根目录运行：

```sh
bash tools/homelab-os/build-package.sh
```

需要 Node.js 26、pnpm 12、Go 1.26.12（`homelab-os/agent/go.mod` 的要求）。
脚本会在 `homelab-os/` 中安装冻结的依赖、运行 `pnpm build` 并交叉编译
`linux/amd64` 的 `homelab-agent`，然后把生成物放进
`immortalwrt/homelab-os/payload/`。该目录被 `.gitignore` 忽略，不入库。
`x86_64_openwrt.yml` 的两个 job 都已包含这三套工具和这一步，手动本地构建也
必须先运行它。

## 固件里的位置

| 路径 | 用途 |
| --- | --- |
| `/usr/local/bin/homelab-agent` | 控制台与采集服务；`homelab-guard` 是同一文件的符号链接 |
| `/usr/share/homelab-os/dist/` | 无需联网字体的浏览器资源 |
| `/usr/share/homelab-os/site.example.json` | 合成示例，不是可用的真实配置 |
| `/etc/init.d/homelab-agent`、`homelab-guardian` | procd 服务；前者绑定 `127.0.0.1:4180` |
| `/etc/init.d/homelab-https`、`/usr/share/homelab-os/haproxy-homelab.cfg` | HAProxy LAN TLS 入口，转发到回环控制台 |
| `/usr/lib/lua/luci/controller/homelab_os.lua` | LuCI「服务 → HomeLab OS」入口，跳转到当前主机的 8443 端口 |
| `/etc/homelab-os/` | 你的真实配置、认证状态和指标数据库（首次启动前为空） |
| `/etc/homelab-safeops/` | 暂停/限速事务、救援状态（由 agent 创建） |

`lib/upgrade/keep.d/homelab-os` 在 sysupgrade 时保留 `/etc/homelab-os/` 与
`/etc/homelab-safeops/`。不要把真实配置提交进仓库或放进包载荷。

## 首次开机

控制台仍按 HomeLab OS 的安全模型只监听回环。首次用 SSH 登录路由器：

```sh
mkdir -p /etc/homelab-os
chmod 700 /etc/homelab-os
cp /usr/share/homelab-os/site.example.json /etc/homelab-os/site.json
vi /etc/homelab-os/site.json   # 填真实地址、网口、挂载和探测目标
chmod 600 /etc/homelab-os/site.json
/usr/local/bin/homelab-agent --init-auth -out /etc/homelab-os/auth.json
```

`--init-auth` 会在你自己的终端里提示输入控制台密码。只在路由器终端输入，
不要把密码或令牌发到聊天里。若使用本机的 OpenClash API，将
`MIHOMO_SECRET=...` 写进 `/etc/homelab-os/agent.env`（`chmod 600`），然后：

```sh
/etc/init.d/homelab-guardian enable
/etc/init.d/homelab-agent enable
/etc/init.d/homelab-guardian start
/etc/init.d/homelab-agent start
```

在电脑上建立只绑定回环的 SSH 转发：

```sh
ssh -N -L 18080:127.0.0.1:4180 root@<路由器地址>
```

然后打开 `http://127.0.0.1:18080`。`allowedHosts` 默认包含 `127.0.0.1` 与
`localhost`；LAN 直接访问 4180 会被拒绝。

## 内网 HTTPS 与 LuCI

固件的 `homelab-https` 服务在 `homelab-agent` 之后启动。它使用独立的
`/usr/share/homelab-os/haproxy-homelab.cfg` 监听 `0.0.0.0:8443`，通过
`/etc/homelab-safeops/rescue.pem`（由 agent 首次启动时生成的带网关 IP 的自签证书）
提供 TLS，并把请求反向代理到 `127.0.0.1:4180`。首次开机时，
`/etc/uci-defaults/90-homelab-https` 启用这个服务并在 `firewall` 配置中添加
`Allow-LAN-HomeLab-HTTPS`：仅允许 `lan` 区域访问 TCP 8443。这里不使用 Caddy，
也不修改全局 `/etc/haproxy.cfg`。

LuCI 登录后，「服务 → HomeLab OS」会读取当前请求的 Host，并 302 跳转到
`https://<当前主机>:8443/`。HomeLab OS 的 API 和资源都固定以 `/` 为根，所以
没有为它强加 `/homelab/` 子路径。使用 IP 访问时证书匹配；若用域名访问，自签
证书可能不包含该名称，需要自行使用受信任的证书或改名访问。

如果旧安装曾手工在 `/etc/haproxy.cfg` 写入了 `listen homelab_https`，升级到本包
前应删除那段手工配置；否则旧监听和独立服务都会占用 8443。升级前仍应先备份
`/etc/config/firewall`、旧 `/etc/haproxy.cfg` 和 HomeLab 数据。

## 核对与维护

- `tools/homelab-os/build-package.sh` 会打印 Node、pnpm、Go、源快照提交与产物
  大小；`immortalwrt/verify-firmware.sh` 在组装后检查二进制、Web、init 脚本、
  manifest，并拒绝固件中出现真实 `site.json`、`auth.json` 或 `agent.env`。
- 包只包含当前 `homelab-os/` 快照。要升级时，把新的上游源码替换到
  `homelab-os/`（保留本目录、包 Makefile 与仓库钩子），重跑构建脚本，再让
  Actions 构建新固件。`/etc/homelab-os/` 由 keep.d 和 sysupgrade 保留；部署前
  仍请做自己的配置备份。
- 网页静态资源和二进制一起发布。只改网页时按 HomeLab OS 规则只替换
  `/usr/share/homelab-os/dist/` 并重启 `homelab-agent`；不要动全局网络。
- 删除软件：先停止并禁用三个 HomeLab 服务，再删除
  `/usr/local/bin/homelab-agent`、`homelab-guard`、`/usr/share/homelab-os/`、
  `/etc/init.d/homelab-{agent,guardian,https}`、
  `/usr/lib/lua/luci/controller/homelab_os.lua`、
  `/etc/uci-defaults/90-homelab-https`、`/lib/upgrade/keep.d/homelab-os`。
  `/etc/homelab-os/` 与 `/etc/homelab-safeops/` 是个人状态，确认不再需要后手动处理。
