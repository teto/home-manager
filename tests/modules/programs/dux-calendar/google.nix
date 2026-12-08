{ config, ... }:
{
  programs.dux-calendar = {
    enable = true;
    package = config.lib.test.mkStubPackage {
      name = "dcal";
      outPath = "@dux-calendar@";
    };
    quickshellPackage = null;
  };

  accounts.calendar.accounts.personal = {
    dux-calendar.enable = true;
    remote.type = "google_calendar";
  };

  test.asserts.assertions.expected = [
    ''
      accounts.calendar.accounts.personal: dux-calendar cannot configure Google calendars declaratively.
      Run `dcal account add google` instead, or set accounts.calendar.accounts.personal.dux-calendar.enable = false.
    ''
  ];
}
