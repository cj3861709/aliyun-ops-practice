# quest 004 补充：IPv6 的 `ip6tables` 同名链

**日期**: 2026-11-17
**关联**: `quests/004-findings.md`、`my-journal/013-8090白名单与deadman.md`

## 目标

quest 004 只处理了 IPv4。8090 同时监听 `[::]:8090`，这次补做 IPv6 侧的白名单，
验证 `ip6tables` 能拦、能放行、能干净回滚。

## 先看现状

```text
ip6tables -S INPUT                 # -P INPUT ACCEPT，无自定义链
ip6tables -S | grep OPS8090v6      # 空
ip -6 addr show scope global       # 空：没有全局 IPv6
ss -tlnp | grep 8090               # 0.0.0.0:8090 和 [::]:8090
curl -g -o /dev/null -w '%{http_code}' 'http://[::1]:8090/'   # 200
```

**结论**：IPv6 处于监听状态，但这台机没有全局 IPv6，公网 IPv6 目前进不来；
`[::]:8090` 属于潜在暴露。

## 变更

```text
ip6tables -N OPS8090v6
ip6tables -A OPS8090v6 -j DROP
ip6tables -I INPUT 1 -p tcp --dport 8090 -j OPS8090v6
curl -g 'http://[::1]:8090/'       # 000 超时
ip6tables -I OPS8090v6 1 -s ::1 -j ACCEPT
curl -g 'http://[::1]:8090/'       # 200
```

## 判分

| 编号 | 检查 | 结果 |
|---|---|---|
| J1 | `OPS8090v6` 链存在 | ✅ |
| J2 | `INPUT` 有 `tcp/8090` 跳转 | ✅ |
| J3 | 链尾是 `DROP` | ✅ |
| J4 | 未放行时 `[::1]:8090` = 000 | ✅ |
| J5 | 放行 `::1` 后 = 200 | ✅ |
| J6 | 回滚后链计数 = 0 | ✅ |
| J7 | 回滚后 `[::1]:8090` = 200 | ✅ |
| J8 | IPv4 `127.0.0.1:8090` 未受影响 | ✅ |

## 回滚与 deadman

```text
F=/root/ops-lab/quests/004-rollback-v6.sh
printf '%s\n' '#!/bin/bash' 'IP6=/usr/sbin/ip6tables' > $F
printf '%s\n' '$IP6 -D INPUT -p tcp --dport 8090 -j OPS8090v6' >> $F
printf '%s\n' '$IP6 -F OPS8090v6' '$IP6 -X OPS8090v6' >> $F
chmod 755 $F
at now + 15 minutes -f $F
```

实测：deadman 挂上后手动回滚，`ip6tables -S | grep -c OPS8090v6` = 0，
`[::1]:8090` 回到 200，`atrm` 取消任务，`atq` 为空。

## 结论

- `ip6tables` 同名链可行，IPv6 侧同样能拦截、放行和回滚；
- 当前没有全局 IPv6，公网不可达，属于潜在暴露；
- 将来上双栈时，把 `OPS8090v6` 的跳转和放行规则补上，并把管理来源 IPv6 加进白名单；
- 规则同样不持久化，重启后需要重新加载。

## 遗留

- 管理来源 IPv6 白名单还没有（目前只放行 `::1`）；
- `ip6tables` 规则没有做持久化；
- 如果以后分配了全局 IPv6，需要重新跑一遍 J1–J8。
