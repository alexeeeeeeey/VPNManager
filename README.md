# VPN Manager

Веб-панель для управления Xray, Zapret2, DNS и маршрутами устройств на OpenWrt.

## Установка

Под `root` в Bash:

```bash
bash <(curl -fsSL https://raw.githubusercontent.com/alexeeeeeeey/VPNManager/main/install.sh)
```

На чистом OpenWrt без Bash и curl:

```sh
wget -O /tmp/vpn-manager-install.sh https://raw.githubusercontent.com/alexeeeeeeey/VPNManager/main/install.sh && sh /tmp/vpn-manager-install.sh
```

Готовый пакет OpenWrt можно передать установщику напрямую, например `sh install.sh ./vpn-manager.ipk`. Для сборки пакета используйте workflow [OpenWrt package](.github/workflows/openwrt.yml).

## Вход

На OpenWrt откройте панель по LAN-адресу роутера, например [http://192.168.1.1:9080](http://192.168.1.1:9080). Логин и пароль выводятся при первой установке.

### Вход по клиентскому сертификату

Если HTTPS уже настроен, добавьте в `/etc/vpn-manager/config.json` поле `"tlsClientCA": "/etc/vpn-manager/client-ca.pem"` рядом с `tlsCert` и `tlsKey`, включите HTTPS и перезапустите панель. В PEM-файл поместите публичный сертификат отдельного CA для этой панели. Каждый действующий клиентский сертификат, подписанный доверенным CA, даёт права администратора панели.

Выпустите для каждого устройства клиентский сертификат с назначением `clientAuth`, упакуйте его и ключ в защищённый паролем файл PKCS#12 (`.p12`) и импортируйте его в хранилище сертификатов устройства или браузера. Откройте панель по HTTPS и выберите клиентский сертификат, если браузер запросит выбор. Без клиентского сертификата доступен обычный вход по паролю.

## Возможности

- Импорт VPN-подписок, ссылок и JSON Xray, проверка задержки и обновление подписок.
- Общие правила и пресеты для устройств с прямым выходом, VPN, Zapret2 или блокировкой.
- Запуск Xray без VPN-профиля и подбор TLS-стратегии Zapret2 на заданных доменах.
- Настраиваемая DNS-цепочка через Xray, DoH и обычные DNS-серверы.
- Графики CPU, памяти и трафика, устройства LAN и журнал.
- Смена пароля, порта и темы, настройка автообновления.

## Торренты напрямую

При запуске маршрутизации панель сама добавляет исключение для TCP и UDP с меткой DSCP 8 (`CS1`) на LAN, для IPv4 и IPv6. Оно срабатывает до пресетов панели, включая блокирующие. При наличии обычного маршрута в интернет помеченные пакеты идут напрямую, мимо Xray. Метка действует для любого устройства в LAN, поэтому используйте её только для трафика, который хотите отправлять напрямую.

**Windows.** Один раз выполните в PowerShell от администратора и перезапустите qBittorrent. Политика сохраняется после перезагрузки. Для другого клиента замените имя политики и имя EXE. [Документация Microsoft](https://learn.microsoft.com/powershell/module/netqos/new-netqospolicy)

```powershell
New-NetQosPolicy -Name "qBittorrent-Direct" -AppPathNameMatchCondition "qbittorrent.exe" -DSCPAction 8
```

**Linux.** Запускайте торрент-клиент (например, `qbittorrent-nox`) от отдельного пользователя. Добавьте блок в постоянную конфигурацию nftables на компьютере (обычно `/etc/nftables.conf`), заменив `1234` на UID этого пользователя. Загрузите конфигурацию через службу nftables и включите её автозапуск. [Документация nftables](https://netfilter.org/projects/nftables/manpage.html)

```nft
table inet torrent_qos {
    chain output {
        type filter hook output priority mangle; policy accept;
        meta skuid 1234 meta l4proto { tcp, udp } ip dscp set cs1
        meta skuid 1234 meta l4proto { tcp, udp } ip6 dscp set cs1
    }
}
```

**macOS.** В Transmission можно сохранить метку для соединений с пирами. Закройте приложение, выполните команду и откройте его снова. Трекеры и другой трафик приложения могут идти по обычным правилам панели. [Документация Transmission](https://github.com/transmission/transmission/blob/main/docs/Editing-Configuration-Files.md#macos)

```sh
defaults write org.m0k.transmission PeerSocketTOS -string cs1
```

Для проверки нужно запустить загрузку и посмотреть, растут ли счётчики у правил `dscp cs1` в выводе `nft list chain inet vpn_manager prerouting` на роутере.

## Удаление

```bash
bash <(curl -fsSL https://raw.githubusercontent.com/alexeeeeeeey/VPNManager/main/uninstall.sh)
```

На OpenWrt без Bash и curl:

```sh
wget -O /tmp/vpn-manager-uninstall.sh https://raw.githubusercontent.com/alexeeeeeeey/VPNManager/main/uninstall.sh && sh /tmp/vpn-manager-uninstall.sh
```

Данные панели сохраняются в `/etc/vpn-manager/`. Для удаления данных передайте скрипту `--purge`.
