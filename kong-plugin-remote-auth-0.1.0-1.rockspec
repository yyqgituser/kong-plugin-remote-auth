local plugin_name = "remote-auth"
local package_name = "kong-plugin-" .. plugin_name
local package_version = "0.1.0"
local rockspec_revision = "1"

package = package_name

version = package_version .. "-" .. rockspec_revision

source = {
    url = "git+https://github.com/yyqgituser/kong-plugin-remote-auth.git",
    tag = "v" .. package_version,
}

description = {
    summary = "Kong plugin that authenticates request via a remote auth server.",
    license = "MIT",
}

dependencies = {
    "lua >= 5.1",
}

build = {
    type = "builtin",
    modules = {
        
    }
}


