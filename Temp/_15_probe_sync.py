import io


def edit(p, pairs):
    s = io.open(p, encoding='utf-8').read()
    o = s
    for a, b in pairs:
        s = s.replace(a, b)
    if s != o:
        io.open(p, 'w', encoding='utf-8', newline='\n').write(s)
        print('edited', p)


common_proto = [
    ('"save_rev"', '"saveRev"'), ("'save_rev'", "'saveRev'"),
    ('"zone_id"', '"zoneId"'), ('"has_save"', '"hasSave"'),
    ('"client_version"', '"clientVersion"'), ('"api_version"', '"apiVersion"'),
    ('"anonymous_code"', '"anonymousCode"'),
    ('"schema_version"', '"schemaVersion"'), ('"no_save"', '"noSave"'),
    ('"rev_conflict"', '"revConflict"'),
    ('"rate_limited"', '"rateLimited"'), ('"invalid_token"', '"invalidToken"'),
    ('"not_authed"', '"notAuthed"'),
    ('"too_large"', '"tooLarge"'), ('"request_id"', '"requestId"'),
    ('"upgrade_required"', '"upgradeRequired"'),
    ('"min_client_version"', '"minClientVersion"'), ('"min_api_version"', '"minApiVersion"'),
    ('"invalid_code"', '"invalidCode"'), ('"platform_unavailable"', '"platformUnavailable"'),
    ('"realname_verified"', '"realnameVerified"'), ('"age_band"', '"ageBand"'),
    ('"dev_code"', '"devCode"'),
    ('"id_number"', '"idNumber"'), ('"bad_payload"', '"badPayload"'),
    ('"no_base_url"', '"noBaseUrl"'),
]

# 1) transport probe
edit('tests/_netA_transport_probe.gd', common_proto + [
    ('net.call("get_save")', 'net.call("GetSave")'),
    ('net.call("put_save"', 'net.call("PutSave"'),
    ('net.call("login"', 'net.call("Login"'),
    ('net.call("clear_auth")', 'net.call("ClearAuth")'),
    ('net.call("is_authed")', 'net.call("IsAuthed")'),
    ('net.call("auth_uid")', 'net.call("AuthUid")'),
    ('str(errors[0].get("op")) == "get_save"', 'str(errors[0].get("op")) == "getSave"'),
    ('str(errors.back().get("op")) == "get_save"', 'str(errors.back().get("op")) == "getSave"'),
    ('str(errors.back().get("op")) == "put_save"', 'str(errors.back().get("op")) == "putSave"'),
])

# 2) generic request probe
edit('tests/_netA_generic_request_probe.gd', common_proto + [
    ('func configure(network_config: Dictionary) -> void:', 'func Configure(networkConfig: Dictionary) -> void:'),
    ('func set_token(value: String) -> void:', 'func SetToken(value: String) -> void:'),
    ('func request(method: int, path: String, body: Variant = null) -> Dictionary:', 'func Request(method: int, path: String, body: Variant = null) -> Dictionary:'),
    ('net.call("request"', 'net.call("Request"'),
    ('net.call("get_save")', 'net.call("GetSave")'),
    ('net.call("put_save"', 'net.call("PutSave"'),
    ('net.call("login"', 'net.call("Login"'),
    ('net.call("is_authed")', 'net.call("IsAuthed")'),
])

# 3) notifier probe
edit('tests/_netA_notifier_probe.gd', common_proto + [
    ('notifier.setup(kernel)', 'notifier.Setup(kernel)'),
])

# 4) social probe
edit('tests/_netA_social_probe.gd', [
    ('social.call("chat_send"', 'social.call("ChatSend"'),
    ('social.call("chat_history"', 'social.call("ChatHistory"'),
    ('social.call("chat_subscribe"', 'social.call("ChatSubscribe"'),
    ('social.call("chat_unsubscribe")', 'social.call("ChatUnsubscribe")'),
    ('social.call("active_channel")', 'social.call("ActiveChannel")'),
    ('social.call("rank_submit"', 'social.call("RankSubmit"'),
    ('social.call("rank_top"', 'social.call("RankTop"'),
    ('social.call("mail_list")', 'social.call("MailList")'),
    ('social.call("mail_claim"', 'social.call("MailClaim"'),
    ('social.call("channel_id_for"', 'social.call("ChannelIdFor"'),
    ('open_service.call("chat_send"', 'open_service.call("ChatSend"'),
    ('open_service.call("chat_subscribe"', 'open_service.call("ChatSubscribe"'),
    ('open_service.call("active_channel")', 'open_service.call("ActiveChannel")'),
    ('open_service.call("chat_unsubscribe")', 'open_service.call("ChatUnsubscribe")'),
    ('open_service.call("rank_top"', 'open_service.call("RankTop"'),
    ('open_service.call("mail_list")', 'open_service.call("MailList")'),
    ('for method in ["chat_send", "chat_subscribe", "chat_unsubscribe", "chat_history", "rank_submit", "rank_top", "mail_list", "mail_claim"]:',
     'for method in ["ChatSend", "ChatSubscribe", "ChatUnsubscribe", "ChatHistory", "RankSubmit", "RankTop", "MailList", "MailClaim"]:'),
])

# 5) version gate probe
edit('tests/_netA_version_gate_probe.gd', common_proto + [
    ('func login(code: String, anonymous_code: String, client_version: String, platform_name: String = "douyin") -> Dictionary:',
     'func Login(code: String, anonymousCode: String, clientVersion: String, platformName: String = "douyin") -> Dictionary:'),
    ('calls.append({"code": code, "client_version": client_version})',
     'calls.append({"code": code, "clientVersion": clientVersion})'),
    ('func clear_auth() -> void:', 'func ClearAuth() -> void:'),
    ('func configure(_cfg: Dictionary) -> void:', 'func Configure(_cfg: Dictionary) -> void:'),
    ('func set_token(value: String) -> void:', 'func SetToken(value: String) -> void:'),
    ('func request(method: int, path: String, body: Variant) -> Dictionary:', 'func Request(method: int, path: String, body: Variant) -> Dictionary:'),
    ('net.setup(kernel,', 'net.Setup(kernel,'),
    ('net.login(', 'net.Login('),
    ('net.is_authed()', 'net.IsAuthed()'),
    ('net.auth_uid()', 'net.AuthUid()'),
])

# 6) ws socket probe
edit('tests/_netA_ws_socket_probe.gd', [
    ('func connect_socket() -> Dictionary:', 'func ConnectSocket() -> Dictionary:'),
    ('_state = "online"', 'state = "online"'),
    ('state_changed.emit("online")', 'StateChanged.emit("online")'),
    ('func send(payload: Variant) -> Dictionary:', 'func Send(payload: Variant) -> Dictionary:'),
    ('message_received.emit({"echo": payload})', 'MessageReceived.emit({"echo": payload})'),
    ('sock.state()', 'sock.State()'),
    ('sock.is_open()', 'sock.IsOpen()'),
    ('sock.connect_socket()', 'sock.ConnectSocket()'),
    ('sock.send({})', 'sock.Send({})'),
    ('sock.has_signal("stateChanged") and sock.has_signal("message_received") and sock.has_signal("closed")',
     'sock.has_signal("StateChanged") and sock.has_signal("MessageReceived") and sock.has_signal("Closed")'),
    ('sock.has_method("is_open") and sock.has_method("connect_socket") and sock.has_method("send")',
     'sock.has_method("IsOpen") and sock.has_method("ConnectSocket") and sock.has_method("Send")'),
    ('sock.configure("wss://x")', 'sock.Configure("wss://x")'),
    ('str(sock.get("_url"))', 'str(sock.get("url"))'),
    ('sock.close_socket()', 'sock.CloseSocket()'),
    ('fake.state_changed.connect', 'fake.StateChanged.connect'),
    ('fake.message_received.connect', 'fake.MessageReceived.connect'),
    ('fake.state()', 'fake.State()'),
    ('fake.connect_socket()', 'fake.ConnectSocket()'),
    ('fake.send(payload)', 'fake.Send(payload)'),
    ('fake.closed.connect', 'fake.Closed.connect'),
    ('fake.close_socket()', 'fake.CloseSocket()'),
])

# 7) netB save remote probe (duck-typed stub)
edit('tests/_netB_save_remote_probe.gd', common_proto + [
    ('func get_save() -> Dictionary:', 'func GetSave() -> Dictionary:'),
    ('func put_save(rev: int, data: Dictionary) -> Dictionary:', 'func PutSave(rev: int, data: Dictionary) -> Dictionary:'),
])

# 8) net zone probe
edit('tests/_net_zone_probe.gd', common_proto + [
    ('net.call("zone_id")', 'net.call("ZoneId")'),
    ('net.call("set_zone_id"', 'net.call("SetZoneId"'),
    ('net.call("login"', 'net.call("Login"'),
    ('net.call("get_save")', 'net.call("GetSave")'),
    ('net.call("put_save"', 'net.call("PutSave"'),
    ('net_default.call("zone_id")', 'net_default.call("ZoneId")'),
    ('net_default.call("login"', 'net_default.call("Login"'),
    ('net_z3.call("zone_id")', 'net_z3.call("ZoneId")'),
    ('net_z3.call("login"', 'net_z3.call("Login"'),
    ('?zone_id=', '?zoneId='),
])

# 9) relogin probe
edit('tests/_netB_relogin_probe.gd', common_proto)

# 10) account probe
edit('tests/_netC_account_probe.gd', common_proto + [
    ('func login(code: String, anonymous_code: String, client_version: String, Platform: String = "douyin") -> Dictionary:',
     'func Login(code: String, anonymousCode: String, clientVersion: String, platform: String = "douyin") -> Dictionary:'),
    ('calls.append({"code": code, "anonymous_code": anonymous_code, "client_version": client_version, "Platform": Platform})',
     'calls.append({"code": code, "anonymousCode": anonymousCode, "clientVersion": clientVersion, "platform": platform})'),
    ('func clear_auth() -> void:', 'func ClearAuth() -> void:'),
    ('service.clear()', 'service.Clear()'),
    ('call.get("anonymous_code", "x")', 'call.get("anonymousCode", "x")'),
    ('call.get("client_version", "")', 'call.get("clientVersion", "")'),
])

# 11) netD http smoke
edit('tests/_netD_http_smoke.gd', common_proto)

# 12) netZ full chain
edit('tests/_netZ_full_chain_probe.gd', common_proto + [
    ('for method in ["login", "get_save", "put_save", "clear_auth", "is_authed", "auth_uid"]:',
     'for method in ["Login", "GetSave", "PutSave", "ClearAuth", "IsAuthed", "AuthUid"]:'),
    ('for method in ["chat_send", "chat_subscribe", "chat_unsubscribe", "chat_history", "rank_submit", "rank_top", "mail_list", "mail_claim"]:',
     'for method in ["ChatSend", "ChatSubscribe", "ChatUnsubscribe", "ChatHistory", "RankSubmit", "RankTop", "MailList", "MailClaim"]:'),
    ('Kernel.Net.is_authed()', 'Kernel.Net.IsAuthed()'),
    ('Kernel.Net.auth_uid()', 'Kernel.Net.AuthUid()'),
    ('Kernel.Net.get_save()', 'Kernel.Net.GetSave()'),
    ('Kernel.Net.put_save(', 'Kernel.Net.PutSave('),
    ('Kernel.Social.is_enabled(', 'Kernel.Social.IsEnabled('),
    ('Kernel.Social.chat_send(', 'Kernel.Social.ChatSend('),
    ('Kernel.Social.chat_subscribe(', 'Kernel.Social.ChatSubscribe('),
    ('Kernel.Social.active_channel()', 'Kernel.Social.ActiveChannel()'),
    ('Kernel.Social.rank_submit(', 'Kernel.Social.RankSubmit('),
    ('Kernel.Social.mail_claim(', 'Kernel.Social.MailClaim('),
    ('Kernel.Social.chat_history(', 'Kernel.Social.ChatHistory('),
    ('Kernel.Social.rank_top(', 'Kernel.Social.RankTop('),
    ('Kernel.Social.mail_list()', 'Kernel.Social.MailList()'),
    ('Kernel.Social.channel_id_for(', 'Kernel.Social.ChannelIdFor('),
])

# 13) fixtures
edit('tests/_login_timing_probe.gd', common_proto)
edit('tests/_quest_per_character_probe.gd', common_proto)

# 14) grant runes
edit('tests/_grant_runes_to_real_save.gd', [('Kernel.Net.get_save()', 'Kernel.Net.GetSave()')])

# 15) interaction provider probe
edit('tests/_interaction_provider_probe.gd', [('"request_id"', '"requestId"')])
