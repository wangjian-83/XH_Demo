# 地图本地加密缓存的格式常量 , 只给 WorldCache 用 .
extends RefCounted

# 缓存目录、文件名与临时文件名 .
# 地图是临时内容 , 客户端只留一张 , 替换式写入 user:// .
# 口令编译在客户端里 , 只防明文直读与手改 .

const DIR_PATH := "user://world_cache"
# 缓存文件名。
const FILE_NAME := "world.bin"
# 临时文件名。
const TMP_NAME := "world.bin.tmp"

# 加密前的负载布局：[MAGIC(4 字节 ASCII)] [FORMAT_VERSION(u32 小端)] [gzip(JSON 紧凑)]。
# 整份负载再过 FileAccess.open_encrypted_with_pass（AES-256-CBC，随机 IV 由引擎写进文件）。
const MAGIC := "XHW1"
# 缓存格式版本。
const FORMAT_VERSION := 1
# 缓存头字节数。
const HEADER_BYTES := 8

# 口令来源：客户端常量，可被提取，所以只做「不让人直接拿记事本改图」。
const PASSPHRASE := "XunHuanGD.world_cache.v1"

# 解压后 JSON 上限：对齐文档`地图(上传护栏)`「解压后 ≤16MB」。
const MAX_RAW_BYTES := 16 * 1024 * 1024
# 加密文件上限：1024² 快照 gzip 实测值见 E 路报告，4MB 留余量。
const MAX_FILE_BYTES := 4 * 1024 * 1024