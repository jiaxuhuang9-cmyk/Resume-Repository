#! /bin/bash
if rpm -qa libaio &> /dev/null; then
    echo "libaio 已安装，跳过安装"
else
    echo "开始安装依赖"
    dnf -y install libaio &> /dev/null
    if [ $? -ne 0 ]; then
        echo "libaio安装失败"
        exit 1
    fi
fi

echo "进行解压操作"
if ls -l mysql-8.0.45-linux-glibc2.28-x86_64 &> /dev/null; then
    echo "已解压，跳过"
else
    if [ -f mysql-8.0.45-linux-glibc2.28-x86_64.tar.gz ]; then
        tar -xf mysql-8.0.45-linux-glibc2.28-x86_64.tar.gz
        ls -l mysql-8.0.45-linux-glibc2.28-x86_64
    fi
fi

echo "判断是否安装过MariaDB，进行清理"
rpm -qa | grep mariadb | xargs -r dnf remove -y
if [ -f /etc/my.cnf ]; then 
    rm -rf /etc/my.cnf
fi

id mysql &> /dev/null
[ $? -ne 0 ] && useradd -r -s /sbin/nologin mysql

rm -rf /export/server
mkdir -p /export/server
cp -r mysql-8.0.45-linux-glibc2.28-x86_64 /export/server/mysql
chown -R mysql:mysql /export/server/mysql

echo "正在进入MySQL目录，对其进行初始化操作……"
cd /export/server/mysql
bin/mysql --initialize --user=mysql --basedir=/export/server/mysql --datadir=/export/server/mysql/data 2>&1 | tee /tmp/mysqld.log |grep password | awk '{print $NF}' > /tmp/mysql_temp_password.txt
bin/mysql_ssl_rsa_setup --datadir=/export/server/mysql/data &> /dev/null

cat > /etc/my.cnf <<EOF
[mysqld]
port=3306
basedir=/export/server/mysql
datadir=/export/server/mysql/data
socker=/tmp/mysql.sock
character_set_server=utf8
collation_server=utf8_unicode_ci
EOF

cat > /etc/systemd/system/mysqld.service <<EOF
[Unit]
Description=MySQL Server
After=network.target

[Service]
User=mysql
Group=mysql
Type=forking

# mysql 执行命令的路径
ExecStart=/export/server/mysql/bin/mysqld --daemonize --pid-file=/export/server/mysql/data/mysqld.pid
ExecStop=/export/server/mysql/bin/mysqladmin --defaults-file=/export/server/mysql/my.cnf shutdown

TimeoutSec=600

PIDFile=/export/server/mysql/data/mysqld.pid
Restart=on-failure
RestartSec=5s

[Install]
WanteBy=multi-user.target
EOF

echo "正在刷新后台服务，然后启动mysqld……"
systemctl daemon-reload
systemctl start mysqld
systemctl enable mysqld

echo "正在重置mysql管理员密码……"
cd /export/server/mysql
temp_password=`cat /tmp/mysql_temp_password.txt`
bin/mysqladmin -uroot password '123456' -p"$temp_password'

echo 'export PATH=$PATH:/export/server/mysql/bin' >> /etc/profile
source /etc/profile

echo "安装成功"
