# fail2ban 配置副本

    服务器上的 /etc/fail2ban/ 是源，这里是副本。

    ## 文件对应

    - jail.local -> /etc/fail2ban/jail.local
    - jail.d/ops-lab-nginx.local -> /etc/fail2ban/jail.d/
    - jail.d/ops-lab-sshd.local -> /etc/fail2ban/jail.d/
    - filter.d/ops-lab-nginx-404.conf -> /etc/fail2ban/filter.d/

    ## 注意

    `<ADMIN_IP>` 是占位符。
    真实管理 IP 只放在服务器上，不要提交。

    ## 恢复

    cp -a jail.local /etc/fail2ban/
    cp -a jail.d/. /etc/fail2ban/jail.d/
    cp -a filter.d/. /etc/fail2ban/filter.d/
    # 再把 <ADMIN_IP> 换回真实值
    fail2ban-client -t && systemctl reload fail2ban
