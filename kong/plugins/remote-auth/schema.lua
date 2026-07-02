local typedefs = require "kong.db.schema.typedefs"

local schema = {
  name = "remote-auth",
  fields = {
    { consumer = typedefs.no_consumer },
    { protocols = typedefs.protocols_http },
    { config = {
        type = "record",
        fields = {
          {
            auth_server_url = {
              type = "string",
              required = true,
            },
          },
          {
            header_name = {
              type = "string",
              required = true,
              default = "Authorization",
            },
          },
          {
            header_value_override = {
              type = "string",
              required = false,
              default = nil,
            },
          },
          {
            cache_ttl = {
              type = "number",
              required = false,
              default = 0,
              gt = -1,
            },
          },
          {
            upstream_jwt_response_key = {
              type = "string",
              required = false,
              default = nil,
            },
          },
          {
            upstream_jwt_header_name = {
              type = "string",
              required = false,
              default = "X-Auth-Token",
            },
          },
        },
      },
    },
  },
}

return schema