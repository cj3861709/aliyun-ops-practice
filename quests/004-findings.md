# quest 004：8090 iptables 白名单 —— 操作记录

**日期**: 2026-11-10
**环境**: Alibaba Cloud Linux 3，iptables v1.8.5（nf_tables），firewalld active
**目标端口**: 8090

## 现象

- `iptables -S INPUT` 只有 `-P INPUT ACCEPT`，8090 对任何来源开放。
- `curl http://127.0.0.1:8090/` 返回 200；从本机私网地址访问也返回 200。
- 目标：只允许 `127.0.0.1/32` 访问 8090，其余来源 DROP。

## 操作

### 1. 建立自定义链

```text
$ $IPT -N OPS8090
$ $IPT -A OPS8090 -s 127.0.0.1/32 -j ACCEPT
$ $IPT -A OPS8090 -j DROP
$ $IPT -A INPUT -p tcp --dport 8090 -j OPS8090
```

```text
$ $IPT -S OPS8090
-N OPS8090
-A OPS8090 -s 127.0.0.1/32 -j ACCEPT
-A OPS8090 -j DROP

$ $IPT -S INPUT
-P INPUT ACCEPT
-A INPUT -p tcp -m tcp --dport 8090 -j OPS8090
```

### 2. 验证允许与拒绝

```text
$ curl http://127.0.0.1:8090/
allow=200

$ curl --interface 198.51.100.10 http://<私网IP>:8090/
deny=000

$ $IPT -L OPS8090 -v -n
Chain OPS8090 (1 references)
 pkts bytes target     prot opt in     out     source               destination
    6   398 ACCEPT     all  --  *      *       127.0.0.1            0.0.0.0/0
    3   180 DROP       all  --  *      *       0.0.0.0/0            0.0.0.0/0
```

### 3. 回滚脚本

`quests/004-rollback.sh` 只删自己的链，不裸 `-F`：

```bash
#!/bin/bash
export PATH=/usr/sbin:/usr/bin:/sbin:/bin
IPT=/usr/sbin/iptables
$IPT -D INPUT -p tcp --dport 8090 -j OPS8090 2>/dev/null
$IPT -F OPS8090 2>/dev/null
$IPT -X OPS8090 2>/dev/null
L=$($IPT -S 2>/dev/null | grep -c OPS8090 || true)
C=$(curl -s -o /dev/null -w '%{http_code}' http://127.0.0.1:8090/)
[ "$L" -eq 0 ] && [ "$C" = "200" ] && echo OK || echo "FAIL L=$L C=$C"
```

执行结果：`OK`。

### 4. deadman

`quests/004-deadman.sh`，用 `at` 定时执行：

```text
$ echo "$Q/004-deadman.sh" | at now + 2 minutes
job 7 at Tue Nov 10 12:39:00 2026

$ journalctl -t quest004 -n 1
Nov 10 12:39:00 ... quest004: deadman fired
```

正式练习再挂 15 分钟：

```text
job 8 at Tue Nov 10 12:56:00 2026

$ journalctl -t quest004 -n 2
Nov 10 12:39:00 ... quest004: deadman fired
Nov 10 12:56:00 ... quest004: deadman fired
```

两次都真实触发，链被删除，8090 恢复 200/200。

## 验证（J1–J12）

| 编号 | 检查 | 结果 |
|---|---|---|
| J1 | `OPS8090` 链存在 | ✅ |
| J2 | `INPUT` 只有 1 条 8090 跳转 | ✅ |
| J3 | `127.0.0.1/32 ACCEPT` 在 DROP 之前 | ✅ |
| J4 | 链尾是 `DROP` | ✅ |
| J5 | `-P INPUT ACCEPT` 未被修改 | ✅ |
| J6 | 22/80/443 无新增规则 | ✅ |
| J7 | 回环访问 200 | ✅ |
| J8 | 私网访问 000 | ✅ |
| J9 | DROP 计数 3 > 0 | ✅ |
| J10 | 本文件存在 | ✅ |
| J11 | 回滚脚本可执行，且没有裸 `-F` | ✅ |
| J12 | at deadman 实测触发两次 | ✅ |

## 回滚

```bash
bash /root/ops-lab/quests/004-rollback.sh
# 输出 OK
```

## 备注

- `iptables -S OPS8090` 在链不存在时会报 `Incompatible with this kernel.`；这是 iptables-nft 对「链不存在」的提示，不是内核问题。判断链是否存在用 `iptables -S | grep OPS8090`。
- 15 分钟 deadman 到点会删链；做检查要赶在它之前，或者先不挂 `at`。
- 只碰了 8090，没有改 `-P INPUT`，没有碰 22/80/443。
- 私网地址在记录里打码为 `<私网IP>`。
