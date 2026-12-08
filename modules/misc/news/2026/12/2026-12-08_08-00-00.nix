{ config, ... }:
{
  time = "2026-12-08T08:00:00+00:00";
  condition = config.programs.dux-calendar.enable;
  message = ''
    A new module is available: 'programs.dux-calendar'.

    Dux Calendar is a calendar app for Local, Google, Microsoft and CalDAV
    calendars. Calendars from 'accounts.calendar.accounts' with
    'dux-calendar.enable = true' are registered in its database on
    activation.
  '';
}
