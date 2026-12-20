#!/bin/bash -x
MINA_VERSION=mina-mainnet=4.0.5-beta1-bbb1ad8
ARCHIVE_VERSION=mina-archive-mainnet=4.0.5-beta1-bbb1ad8
CODENAME=$(lsb_release -c --short)

sudo rm /etc/apt/sources.list.d/mina*.list
sudo curl -fsSL https://stable.apt.packages.minaprotocol.com/repo-signing-key.asc -o /usr/share/keyrings/mina.asc
echo "deb [signed-by=/usr/share/keyrings/mina.asc] https://stable.apt.packages.minaprotocol.com $CODENAME beta" | sudo tee /etc/apt/sources.list.d/mina-beta.list
sudo apt-get -y update

sudo apt-get install -y --allow-downgrades $MINA_VERSION
sudo apt-get install -y --allow-downgrades $ARCHIVE_VERSION

systemctl --user start mina-archive.service
systemctl --user start mina.service
