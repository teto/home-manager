{
  config,
  lib,
  pkgs,
  ...
}:
let
  inherit (lib)
    literalExpression
    mkEnableOption
    mkIf
    mkOption
    ;

  cfg = config.programs.mcp;
  jsonFormat = pkgs.formats.json { };

  serverModule = lib.types.submodule [
    lib.hm.mcp.serverModule
    { freeformType = jsonFormat.type; }
  ];
in
{
  meta.maintainers = with lib.maintainers; [
    delafthi
    malik
  ];

  options.programs.mcp = {
    enable = mkEnableOption "mcp";

    servers = mkOption {
      type = lib.types.attrsOf serverModule;
      default = { };
      example = literalExpression ''
        {
          everything = {
            command = "npx";
            args = [ "-y" "@modelcontextprotocol/server-everything" ];
          };
          context7 = {
            url = "https://mcp.context7.com/mcp";
            headers.CONTEXT7_API_KEY = "{env:CONTEXT7_API_KEY}";
          };
          codeberg = {
            command = "/path/to/forgejo-mcp";
            args = [ "transport" "stdio" "--url" "https://codeberg.org" ];
            env.FORGEJO_ACCESS_TOKEN.file = "/run/secrets/codeberg_token";
          };
        }
      '';
      description = ''
        MCP server configurations written to {file}`$XDG_CONFIG_HOME/mcp/mcp.json`.

        Each server is either a local (stdio) server via {option}`command`
        or a remote (HTTP/SSE) server via {option}`url`.

        Besides declared options, arbitrary MCP fields are allowed.
      '';
    };
  };

  config = mkIf cfg.enable {
    assertions = lib.concatLists (
      lib.mapAttrsToList (name: server: [
        {
          assertion = (server.command != null) != (server.url != null);
          message = ''
            programs.mcp.servers.${name}: exactly one of `command` or `url` must be set.
          '';
        }
        {
          assertion = server.url == null || (server.args == [ ] && server.env == { });
          message = ''
            programs.mcp.servers.${name}: `args` and `env` are only valid for local servers (`command`).
          '';
        }
        {
          assertion = server.headers == { } || server.url != null;
          message = ''
            programs.mcp.servers.${name}: `headers` is only valid for remote servers (`url`).
          '';
        }
        {
          assertion =
            !(server.enabled != null && server ? disabled && server.disabled != null)
            || server.enabled != server.disabled;
          message = ''
            programs.mcp.servers.${name}: `enabled` and `disabled` are set to incompatible values.
          '';
        }
      ]) cfg.servers
    );

    xdg.configFile = mkIf (cfg.servers != { }) {
      "mcp/mcp.json".source = jsonFormat.generate "mcp.json" {
        mcpServers = lib.mapAttrs (
          _: server:
          lib.hm.mcp.transformMcpServer {
            inherit server;
            extraTransforms = [ lib.hm.mcp.addType ];
            exclude = [ "serverUrl" ];
          }
        ) cfg.servers;
      };
    };
  };
}
