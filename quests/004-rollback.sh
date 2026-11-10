#!/bin/bash
export PATH=/usr/sbin:/usr/bin:/sbin:/bin
IPT=/usr/sbin/iptables
$IPT -D INPUT -p tcp --dport 8090 -j OPS8090 2>/dev/null
$IPT -F OPS8090 2>/dev/null
$IPT -X OPS8090 2>/dev/null
L=$($IPT -S 2>/dev/null | grep -c OPS8090 || true)
C=$(curl -s -o /dev/null -w '%{http_code}' http://127.0.0.1:8090/)
[ "$L" -eq 0 ] && [ "$C" = "200" ] && echo OK || echo "FAIL L=$L C=$C"
