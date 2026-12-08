{
  config,
  lib,
  pkgs,
  ...
}:

let
  inherit (lib)
    concatMapStrings
    escapeShellArg
    escapeShellArgs
    filterAttrs
    getExe
    literalExpression
    mkEnableOption
    mkIf
    mkOption
    mkPackageOption
    optionalString
    types
    ;

  cfg = config.programs.dux-calendar;

  jsonFormat = pkgs.formats.json { };

  duxAccounts = lib.attrValues (
    filterAttrs (_: a: a.dux-calendar.enable) config.accounts.calendar.accounts
  );

  # Google accounts (type = null) are rejected by an assertion; keep them out
  # of the activation script so evaluation reaches the assertion.
  registrableAccounts = lib.filter (a: a.dux-calendar.type != null) duxAccounts;

  dcal = getExe cfg.package;

  # Shell snippet registering a single account, unless an account with the
  # same display name already exists in the dux-calendar database.
  addAccount =
    account:
    let
      dux = account.dux-calendar;
      inherit (account) remote;
      name = escapeShellArg dux.displayName;
      pwCmd = escapeShellArgs remote.passwordCommand;
      withPassword =
        cmd: if remote.passwordCommand == null then "${cmd} </dev/null" else "${pwCmd} | ${cmd}";

      cmd =
        {
          local = "${dcal} account add local ${escapeShellArg account.local.path} --name ${name}";

          caldav = withPassword (
            "${dcal} account add caldav"
            + " --url ${escapeShellArg remote.url}"
            + " --username ${escapeShellArg remote.userName}"
            + " --name ${name}"
            + optionalString dux.insecure " --insecure"
          );

          icloud = withPassword "${dcal} account add icloud --username ${escapeShellArg remote.userName} --name ${name}";

          ical = withPassword (
            "${dcal} account add ical ${escapeShellArg remote.url} --name ${name}"
            + optionalString (remote.userName != null) " --username ${escapeShellArg remote.userName}"
          );
        }
        .${dux.type};
    in
    ''
      if ! grep -qxF -- ${name} <<< "$duxExisting"; then
        verboseEcho "Adding dux-calendar account "${name}
        duxAdd() { ${cmd}; }
        run duxAdd || warnEcho "dux-calendar: failed to add account "${name}
      fi
    '';
in
{
  meta.maintainers = with lib.maintainers; [ teto ];

  options = {
    programs.dux-calendar = {
      enable = mkEnableOption "Dux Calendar, a calendar app for Local, Google, Microsoft and CalDAV calendars";

      package = mkPackageOption pkgs "dux-calendar" { };

      quickshellPackage = mkPackageOption pkgs "quickshell" {
        nullable = true;
        extraDescription = "Quickshell is required at runtime to display the calendar UI.";
      };

      settings = mkOption {
        inherit (jsonFormat) type;
        default = { };
        example = literalExpression ''
          {
            remindersEnabled = true;
            use24HourClock = true;
            defaultReminderMinutes = 10;
          }
        '';
        description = ''
          UI settings written to {file}`$XDG_CONFIG_HOME/dankcal/ui-settings.json`.
        '';
      };

      systemd = {
        enable = mkEnableOption "the dux-calendar daemon as a systemd user service";

        target = mkOption {
          type = types.str;
          default = config.wayland.systemd.target;
          defaultText = literalExpression "config.wayland.systemd.target";
          description = "Systemd target to bind the dux-calendar daemon to.";
        };
      };
    };

    accounts.calendar.accounts = mkOption {
      type = types.attrsOf (
        types.submodule (
          { config, name, ... }:
          {
            options.dux-calendar = {
              enable = mkEnableOption ''
                registration of this calendar in dux-calendar.

                Accounts are added to the dux-calendar database during
                activation (matched by display name) when missing. Existing
                accounts are never modified nor removed, so changing the
                remote of an already-registered account requires removing it
                first with {command}`dcal account remove`'';

              type = mkOption {
                type = types.nullOr (
                  types.enum [
                    "local"
                    "caldav"
                    "icloud"
                    "ical"
                  ]
                );
                default =
                  if config.remote == null then
                    "local"
                  else
                    {
                      caldav = "caldav";
                      http = "ical";
                      google_calendar = null;
                    }
                    .${config.remote.type};
                defaultText = literalExpression ''
                  "local" if remote is null, else "caldav" for remote.type "caldav",
                  "ical" for "http", and null for "google_calendar"
                '';
                description = ''
                  Kind of dux-calendar account to create.

                  - `local`: directory of {file}`.ics` files at `local.path`
                    (compatible with vdirsyncer/khal layouts).
                  - `caldav`: CalDAV server at `remote.url`.
                  - `icloud`: Apple iCloud, using an app-specific password.
                  - `ical`: read-only iCal feed at `remote.url`.

                  Google and Microsoft accounts require an interactive OAuth
                  flow and must be added with {command}`dcal account add`.
                '';
              };

              displayName = mkOption {
                type = types.str;
                default = name;
                defaultText = literalExpression "‹name›";
                description = ''
                  Display name of the account in dux-calendar. Also used to
                  detect whether the account was already registered.
                '';
              };

              insecure = mkOption {
                type = types.bool;
                default = false;
                description = "Skip TLS certificate verification (CalDAV only).";
              };
            };
          }
        )
      );
    };
  };

  config = mkIf cfg.enable {
    assertions = lib.concatMap (
      account:
      let
        dux = account.dux-calendar;
        inherit (account) remote;
        prefix = "accounts.calendar.accounts.${account.name}";
        needsRemote = lib.elem dux.type [
          "caldav"
          "icloud"
          "ical"
        ];
      in
      [
        {
          assertion = dux.type != null;
          message = ''
            ${prefix}: dux-calendar cannot configure Google calendars declaratively.
            Run `dcal account add google` instead, or set ${prefix}.dux-calendar.enable = false.
          '';
        }
        {
          assertion = dux.type == "local" -> account.local.type == "filesystem";
          message = "${prefix}: dux-calendar only supports local calendars with local.type = \"filesystem\".";
        }
        {
          assertion = needsRemote -> remote != null;
          message = "${prefix}: dux-calendar.type = \"${toString dux.type}\" requires `remote` to be set.";
        }
        {
          assertion =
            remote != null
            -> (lib.elem dux.type [
              "caldav"
              "ical"
            ])
            -> remote.url != null;
          message = "${prefix}: dux-calendar requires remote.url to be set.";
        }
        {
          assertion =
            remote != null
            -> (lib.elem dux.type [
              "caldav"
              "icloud"
            ])
            -> (remote.userName != null && remote.passwordCommand != null);
          message = "${prefix}: dux-calendar requires remote.userName and remote.passwordCommand for ${toString dux.type} accounts.";
        }
        {
          assertion =
            remote != null -> dux.type == "ical" -> remote.userName != null -> remote.passwordCommand != null;
          message = "${prefix}: dux-calendar requires remote.passwordCommand when remote.userName is set.";
        }
      ]
    ) duxAccounts;

    home.packages = [
      cfg.package
    ]
    ++ lib.optional (cfg.quickshellPackage != null) cfg.quickshellPackage;

    xdg.configFile."dankcal/ui-settings.json" = mkIf (cfg.settings != { }) {
      source = jsonFormat.generate "ui-settings.json" cfg.settings;
    };

    systemd.user.services.dcal = mkIf cfg.systemd.enable {
      Unit = {
        Description = "Dux Calendar";
        Documentation = "https://github.com/duxlabs-dev/dux-calendar";
        PartOf = [ cfg.systemd.target ];
        After = [ cfg.systemd.target ];
        StartLimitIntervalSec = 60;
        StartLimitBurst = 5;
      };

      Service = {
        ExecStart = "${dcal} run --session --hidden";
        Restart = "on-failure";
        RestartSec = 2;
        Slice = "app.slice";
      };

      Install.WantedBy = [ cfg.systemd.target ];
    };

    home.activation.duxCalendarAccounts = mkIf (registrableAccounts != [ ]) (
      lib.hm.dag.entryAfter [ "writeBoundary" ] ''
        if duxExisting=$(${dcal} --json account list | ${getExe pkgs.jq} -r '.[].displayName'); then
          ${concatMapStrings addAccount registrableAccounts}
        else
          warnEcho "dux-calendar: could not list existing accounts, skipping account registration"
        fi
      ''
    );
  };
}
