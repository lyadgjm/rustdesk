# custom.txt 说明（重要）
#
# 上游 src/common.rs read_custom_client() 的逻辑：
#   base64 解码 -> 用硬编码公钥验签 -> 解析 JSON
# 因此 custom.txt 必须是由 RustDesk 官方定制服务签发的文件，自造的会被静默拒绝。
#
# 我们的做法：直接复用你们现有客户端里的那一份（已签名），不自己生成。
#
# 获取方式（Windows 客户端安装目录）：
#   C:\Program Files\TiangonixRemoteManagerV2\custom.txt
#
# 放进 GitHub Secrets：名称 CUSTOM_TXT，值为该文件的完整内容（单行，末尾不要换行）。
#
# 该文件解码后包含（供参考，不含签名）：
# {
#   "app-name": "TiangonixRemoteManagerV2",
#   "disable-ab": "", "disable-account": "", "disable-installation": "",
#   "disable-settings": "", "disable-tcp-listen": "",
#   "override-settings": {
#     "api-server": "https://rd.tgoim.com",
#     "custom-rendezvous-server": "rd.tgoim.com",
#     "key": "<你的公钥>"
#   },
#   "default-settings": {}
# }
# 注意：里面还含永久访问密码字段，属于机密，绝不能入库。