extends RefCounted

## 网络模块用到的常量：状态词，超时，重试，协议版本和接口路径。
## 相关数值：存档上限 256KB，防抖 5 秒，保留 7 天，超时 15 秒。
## 别在 Transport 和 NetService 里直接写死数字，统一放这里。

## 聊天频道数量。频道号 = hash(uid) % 64。
const CHANNEL_COUNT := 64

## 网络状态只有三种。
const STATE_OFFLINE := "offline"
# 已连上服务器，但还没登录。
const STATE_ONLINE := "online"
# 已登录，token 有效。
const STATE_AUTHED := "authed"
# 三种状态按离线到已登录排列。
const STATES := [STATE_OFFLINE, STATE_ONLINE, STATE_AUTHED]

## 请求超时默认 15 秒（game.json 的 network.requestTimeout 没配时用这个）。
const DEFAULT_TIMEOUT := 15.0
## GET 失败最多重试 3 次，每次等待时间翻倍（1 秒，2 秒，4 秒）。
const RETRY_MAX := 3
# 第一次重试前等多久。
const RETRY_BASE_DELAY := 1.0
# 每重试一次，等待时间乘多少。
const RETRY_FACTOR := 2.0

## 上传请求体大小上限统一放在 ConstDefine 里，存档上传和预检都用这一份。

## 协议版本，请求体里带 apiVersion 和 schemaVersion。
const API_VERSION := 1
# 上传存档用的数据格式版本。
const SCHEMA_VERSION := 1

# 平台授权码登录接口。
const PATH_LOGIN := "/login"
# 读存档和写存档共用的接口。
const PATH_SAVE := "/save"

## 账号相关接口。
## register，loginPassword，loginPhone 和 /login 返回结构一样：uid，token，存档与实名概况。
## sms/send 不用登录（开发环境会回显 devCode）。bindPhone，realname，me 要带 Bearer token。
const PATH_REGISTER := "/register"
# 账号密码登录接口。
const PATH_LOGIN_PASSWORD := "/loginPassword"
# 发送短信验证码接口。
const PATH_SMS_SEND := "/sms/send"
# 手机验证码登录接口。
const PATH_LOGIN_PHONE := "/loginPhone"
# 绑定手机号接口。
const PATH_BIND_PHONE := "/bindPhone"
# 提交实名信息接口。
const PATH_REALNAME := "/realname"
# 续期令牌接口。
const PATH_TOKEN_REFRESH := "/token/refresh"
# 主动登出吊销接口。
const PATH_LOGOUT := "/logout"
# 独立昵称设置接口。
const PATH_NICKNAME := "/nickname"
# 注销账号接口。
const PATH_ACCOUNT_DELETE := "/account/delete"
# 查当前账号概况接口。
const PATH_ME := "/me"
# 账号级羽毛钱包查询接口。
const PATH_WALLET := "/wallet"
# 激励视频奖励入账接口。
const PATH_WALLET_FEATHER_AD := "/wallet/feather/adReward"
# 羽毛消费意图事务接口。
const PATH_WALLET_FEATHER_SPEND := "/wallet/feather/spend"
