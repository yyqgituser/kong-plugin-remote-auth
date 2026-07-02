local helpers = require "spec.helpers"
local cjson = require "cjson"

for _, strategy in helpers.all_strategies() do

  describe("remote-auth plugin (" .. strategy .. ")", function()

    local proxy_client
    local mock_port = 29100

    lazy_setup(function()
      local bp = helpers.get_db_utils(strategy, {
        "routes",
        "services",
        "plugins",
      }, { "remote-auth" })

      local upstream_service = bp.services:insert({
        name = "upstream",
        host = helpers.mock_upstream_host,
        port = helpers.mock_upstream_port,
      })

      -- Route 1: auth server returns 200
      local route_ok = bp.routes:insert({
        hosts = { "auth-ok.test" },
        service = upstream_service,
      })

      bp.plugins:insert({
        name = "remote-auth",
        route = { id = route_ok.id },
        config = {
          auth_server_url = string.format("http://%s:%s/request",
            helpers.mock_upstream_host, helpers.mock_upstream_port),
          header_name = "X-Api-Key",
        },
      })

      -- Route 2: auth server returns 403
      local route_deny = bp.routes:insert({
        hosts = { "auth-deny.test" },
        service = upstream_service,
      })

      bp.plugins:insert({
        name    = "remote-auth",
        route   = { id = route_deny.id },
        config  = {
          auth_server_url = string.format("http://%s:%s/status/403",
            helpers.mock_upstream_host, helpers.mock_upstream_port),
          header_name     = "X-Api-Key",
        },
      })

      -- Route 3: auth server returns 401
      local route_401 = bp.routes:insert({
        hosts   = { "auth-401.test" },
        service = upstream_service,
      })

      bp.plugins:insert({
        name    = "remote-auth",
        route   = { id = route_401.id },
        config  = {
          auth_server_url = string.format("http://%s:%s/status/401",
            helpers.mock_upstream_host, helpers.mock_upstream_port),
          header_name     = "X-Api-Key",
        },
      })

      -- Route 4: header value override
      local route_override = bp.routes:insert({
        hosts   = { "auth-override.test" },
        service = upstream_service,
      })

      bp.plugins:insert({
        name    = "remote-auth",
        route   = { id = route_override.id },
        config  = {
          auth_server_url      = string.format("http://%s:%s/request",
            helpers.mock_upstream_host, helpers.mock_upstream_port),
          header_name          = "X-Api-Key",
          header_value_override = "static-key-123",
        },
      })

      -- Route 5: with caching
      local route_cached = bp.routes:insert({
        hosts   = { "auth-cached.test" },
        service = upstream_service,
      })

      bp.plugins:insert({
        name    = "remote-auth",
        route   = { id = route_cached.id },
        config  = {
          auth_server_url = string.format("http://%s:%s/request",
            helpers.mock_upstream_host, helpers.mock_upstream_port),
          header_name     = "X-Api-Key",
          cache_ttl       = 60,
        },
      })

      -- Route 6: JWT extraction
      local route_jwt = bp.routes:insert({
        hosts   = { "auth-jwt.test" },
        service = upstream_service,
      })

      bp.plugins:insert({
        name    = "remote-auth",
        route   = { id = route_jwt.id },
        config  = {
          auth_server_url           = "http://127.0.0.1:" .. mock_port .. "/auth/jwt",
          header_name               = "X-Api-Key",
          upstream_jwt_response_key = "token",
          upstream_jwt_header_name  = "X-Forwarded-Token",
        },
      })

      -- Route 7: unreachable auth server
      local route_unreachable = bp.routes:insert({
        hosts   = { "auth-down.test" },
        service = upstream_service,
      })

      bp.plugins:insert({
        name    = "remote-auth",
        route   = { id = route_unreachable.id },
        config  = {
          auth_server_url = "http://127.0.0.1:1/auth",
          header_name     = "X-Api-Key",
        },
      })

      -- Custom mock server for JWT response
      local fixtures = {
        http_mock = {
          mock_auth_jwt = [[
            server {
              listen ]] .. mock_port .. [[;

              location = /auth/jwt {
                content_by_lua_block {
                  ngx.status = 200
                  ngx.header["Content-Type"] = "application/json"
                  ngx.say('{"token":"eyJhbGciOiJIUzI1NiJ9.test-payload.signature","user":"test"}')
                }
              }
            }
          ]],
        },
      }

      assert(helpers.start_kong({
        database        = strategy,
        plugins         = "bundled,remote-auth",
        nginx_conf      = "spec/fixtures/custom_nginx.template",
      }, nil, nil, fixtures))
    end)

    lazy_teardown(function()
      helpers.stop_kong()
    end)

    before_each(function()
      proxy_client = helpers.proxy_client()
    end)

    after_each(function()
      if proxy_client then
        proxy_client:close()
      end
    end)

    -- ================================================
    -- Core authentication tests
    -- ================================================
    describe("core authentication", function()

      it("returns 401 when required header is missing", function()
        local res = proxy_client:get("/request", {
          headers = { host = "auth-ok.test" },
        })
        assert.response(res).has.status(401)
        local body = assert.response(res).has.jsonbody()
        assert.matches("Missing", body.message)
      end)

      it("proxies request when auth server returns 200", function()
        local res = proxy_client:get("/request", {
          headers = {
            host = "auth-ok.test",
            ["X-Api-Key"] = "valid-key",
          },
        })
        assert.response(res).has.status(200)
      end)

      it("returns 403 when auth server returns 403", function()
        local res = proxy_client:get("/request", {
          headers = {
            host = "auth-deny.test",
            ["X-Api-Key"] = "any-key",
          },
        })
        assert.response(res).has.status(403)
        local body = assert.response(res).has.jsonbody()
        assert.matches("Authentication failed", body.message)
      end)

      it("returns 401 when auth server returns 401", function()
        local res = proxy_client:get("/request", {
          headers = {
            host = "auth-401.test",
            ["X-Api-Key"] = "any-key",
          },
        })
        assert.response(res).has.status(401)
      end)

      it("returns 502 when auth server is unreachable", function()
        local res = proxy_client:get("/request", {
          headers = {
            host = "auth-down.test",
            ["X-Api-Key"] = "any-key",
          },
        })
        assert.response(res).has.status(502)
        local body = assert.response(res).has.jsonbody()
        assert.matches("unreachable", body.message)
      end)

    end)

    -- ================================================
    -- Header value override tests
    -- ================================================
    describe("header value override", function()

      it("uses override value even without header in request", function()
        local res = proxy_client:get("/request", {
          headers = {
            host = "auth-override.test",
            -- NOT sending X-Api-Key, but override is configured
          },
        })
        assert.response(res).has.status(200)
      end)

      it("uses override value instead of request header", function()
        local res = proxy_client:get("/request", {
          headers = {
            host = "auth-override.test",
            ["X-Api-Key"] = "this-gets-ignored",
          },
        })
        assert.response(res).has.status(200)
      end)

    end)

    -- ================================================
    -- Cache tests
    -- ================================================
    describe("caching", function()

      it("returns same result on repeated requests", function()
        local res1 = proxy_client:get("/request", {
          headers = {
            host = "auth-cached.test",
            ["X-Api-Key"] = "cached-key",
          },
        })
        assert.response(res1).has.status(200)

        local res2 = proxy_client:get("/request", {
          headers = {
            host = "auth-cached.test",
            ["X-Api-Key"] = "cached-key",
          },
        })
        assert.response(res2).has.status(200)
      end)

    end)

    -- ================================================
    -- JWT extraction tests
    -- ================================================
    describe("JWT extraction", function()

      it("extracts token and forwards to upstream", function()
        local res = proxy_client:get("/request", {
          headers = {
            host = "auth-jwt.test",
            ["X-Api-Key"] = "valid-key",
          },
        })
        assert.response(res).has.status(200)
        -- The mock upstream echoes back headers it received
        local body = assert.response(res).has.jsonbody()
        -- Check if our injected header appears in the echoed headers
        local forwarded_token = body.headers and body.headers["x-forwarded-token"]
        assert.is_not_nil(forwarded_token, "expected X-Forwarded-Token header to be forwarded")
        assert.matches("eyJhbGciOiJIUzI1NiJ9", forwarded_token)
      end)

    end)

  end)
end