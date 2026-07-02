local http = require "resty.http"
local cjson = require "cjson.safe"

local RemoteAuthHandler = {
  PRIORITY = 1000,
  VERSION = "0.1.0",
}

local function call_auth_server(conf, header_value)
  local httpc, err = http.new()
  if not httpc then
    kong.log.err("failed to create http client: ", err)
    return nil, "http client creation failed"
  end

  httpc:set_timeout(5000)

  local res, err = httpc:request_uri(conf.auth_server_url, {
    method = "GET",
    headers = {
      [conf.header_name] = header_value,
    },
  })

  if not res then
    kong.log.err("auth server request failed: ", err)
    return nil, err
  end

  return { status = res.status, body = res.body }
end

function RemoteAuthHandler:access(conf)
  local header_value = conf.header_value_override or kong.request.get_header(conf.header_name)

  if not header_value then
    return kong.response.exit(401, {
      message = "Missing required header: " .. conf.header_name,
    })
  end

  local auth_result, err

  if conf.cache_ttl and conf.cache_ttl > 0 then
    local cache_key = "remote_auth:" .. header_value
    auth_result, err = kong.cache:get(
      cache_key,
      { ttl = conf.cache_ttl },
      call_auth_server,
      conf,
      header_value
    )
  else
    auth_result, err = call_auth_server(conf, header_value)
  end

  if err then
    return kong.response.exit(502, { message = "Auth server unreachable" })
  end

  if not auth_result then
    return kong.response.exit(502, { message = "Auth server unreachable" })
  end

  if auth_result.status ~= 200 then
    return kong.response.exit(auth_result.status >= 400 and auth_result.status or 403, {
      message = "Authentication failed",
    })
  end

  -- NEW: Extract JWT from auth response and forward upstream
  if conf.upstream_jwt_response_key and auth_result.body then
    local decoded = cjson.decode(auth_result.body)
    if decoded then
      local token = decoded[conf.upstream_jwt_response_key]
      if token then
        kong.service.request.set_header(conf.upstream_jwt_header_name, token)
      end
    end
  end
end

return RemoteAuthHandler