#!/bin/bash
export PATH=/usr/sbin:/usr/bin:/sbin:/bin
/usr/sbin/iptables -D INPUT -p tcp --dport 8090 -j OPS8090 2>/dev/null
/usr/sbin/iptables -F OPS8090 2>/dev/null
/usr/sbin/iptables -X OPS8090 2>/dev/null
/usr/bin/logger -t quest004 "deadman fired"
