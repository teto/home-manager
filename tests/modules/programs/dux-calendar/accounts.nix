{ config, ... }:
{
  programs.dux-calendar = {
    enable = true;
    package = config.lib.test.mkStubPackage {
      name = "dcal";
      outPath = "@dux-calendar@";
    };
    quickshellPackage = null;
    settings.use24HourClock = true;
    systemd = {
      enable = true;
      target = "graphical-session.target";
    };
  };

  accounts.calendar = {
    basePath = "/home/hm-user/.calendars";
    accounts = {
      local.dux-calendar.enable = true;
      work = {
        dux-calendar = {
          enable = true;
          displayName = "Work";
          insecure = true;
        };
        remote = {
          type = "caldav";
          url = "https://dav.example.com";
          userName = "alice";
          passwordCommand = [
            "pass"
            "show"
            "calendar"
          ];
        };
      };
      holidays = {
        dux-calendar.enable = true;
        remote = {
          type = "http";
          url = "https://example.com/holidays.ics";
        };
      };
      ignored.remote = {
        type = "caldav";
        url = "https://ignored.example.com";
      };
    };
  };

  nmt.script = ''
    assertFileContent home-files/.config/dankcal/ui-settings.json ${builtins.toFile "expected.json" ''
      {
        "use24HourClock": true
      }
    ''}

    serviceFile=home-files/.config/systemd/user/dcal.service
    assertFileExists $serviceFile
    assertFileRegex $serviceFile 'ExecStart=@dux-calendar@/bin/dcal run --session --hidden'
    assertFileRegex $serviceFile 'WantedBy=graphical-session.target'

    activate=activate
    assertFileContains $activate "@dux-calendar@/bin/dcal account add local /home/hm-user/.calendars/local --name local"
    assertFileContains $activate "pass show calendar | @dux-calendar@/bin/dcal account add caldav --url https://dav.example.com --username alice --name Work --insecure"
    assertFileContains $activate "@dux-calendar@/bin/dcal account add ical https://example.com/holidays.ics --name holidays </dev/null"
    assertFileNotRegex $activate 'ignored'
  '';
}
