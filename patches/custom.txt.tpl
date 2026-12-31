{
  "app-name": "TiangonixRemoteManagerV2",
  "arch": "",
  "msi": "",
  "disable-ab": "",
  "disable-account": "",
  "disable-installation": "",
  "disable-settings": "",
  "disable-tcp-listen": "",
  "override-settings": {
    "api-server": "https://rd.tgoim.com",
    "custom-rendezvous-server": "rd.tgoim.com",
    "relay-server": "123.57.73.106:21117",
    "key": "<从现有客户端 custom.txt 提取的 key>"
  },
  "default-settings": {}
}

说明：
1. 官方定制客户端里的 custom.txt 是一段 base64（前段为签发头，后段是上面的 JSON），
   开源版是否接受这份签发头需要在源码中确认；若不接受，就把 override-settings 的
   值写进源码默认值（等价）。
2. 不要在这里写 password 字段；如需固定永久密码，用 GitHub Secrets 注入完整文件。
3. 本文件仅作模板，不入库真实密钥。