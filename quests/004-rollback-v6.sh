#!/bin/bash
IP6=/usr/sbin/ip6tables
$IP6 -D INPUT -p tcp --dport 8090 -j OPS8090v6
$IP6 -F OPS8090v6
$IP6 -X OPS8090v6
