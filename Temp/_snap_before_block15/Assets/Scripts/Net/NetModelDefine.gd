extends RefCounted

## 网络模块常量收口：状态词、重试/超时、契约护栏数值、协议路径与版本号。
## 数值出处：docs/网络模块设计.md（上线硬约束/存档护栏：256KB / 5 秒 / 7 天 / 超时 15）。
## 别在 Transport / NetService 里散写字面量。

## 五服务频道数（§5.3：channelId = hash(uid) % 64）。
const CHANNEL_COUNT := 64

## NETWORK_STATE 的三种合法状态（§5.2）。
const STATE_OFFLINE := "offline"
const STATE_ONLINE := "online"
const STATE_AUTHED := "authed"
const STATES := [STATE_OFFLINE, STATE_ONLINE, STATE_AUTHED]

## 请求超时（game.json network.requestTimeout 缺省时的兜底）。
const DEFAULT_TIMEOUT := 15.0
## 失败重试：指数退避，最多 3 次，只对幂等 GET（§5.2 修订：PUT 在 rev 语义下不幂等，不许重试）。
const RETRY_MAX := 3
const RETRY_BASE_DELAY := 1.0
const RETRY_FACTOR := 2.0

## 上传体上限收口在 ConstDefine.SAVE_BODY_LIMIT（B 路预检与 A 路信封复查共用一份）。

## 协议（§4.1 请求体 apiVersion、§4.3 请求体 schemaVersion）。
const API_VERSION := 1
const SCHEMA_VERSION := 1

const PATH_LOGIN := "/login"
const PATH_SAVE := "/save"

## 账号体系（注册 / 三种登录 / 绑定 / 实名 / 概况）：
## register / loginPassword / loginPhone 与 /login 同壳（uid+token+存档+实名概况）；
## sms/send 未鉴权（开发态回显 devCode）；bindPhone / realname / me 需 Bearer token。
const PATH_REGISTER := "/register"
const PATH_LOGIN_PASSWORD := "/loginPassword"
const PATH_SMS_SEND := "/sms/send"
const PATH_LOGIN_PHONE := "/loginPhone"
const PATH_BIND_PHONE := "/bindPhone"
const PATH_REALNAME := "/realname"
const PATH_ME := "/me"
