{
  config,
  lib,
  pkgs,
  ...
}:
let
  braveDir = "${config.home.homeDirectory}/.config/BraveSoftware/Brave-Origin";
  bravePrefs = "${braveDir}/Default/Preferences";
  braveLocalState = "${braveDir}/Local State";
in
{
  programs.brave = {
    enable = true;
    package = pkgs.brave-origin;
    commandLineArgs = [
      "--ozone-platform=wayland"
      "--password-store=gnome-libsecret"
      "--enable-features=AcceleratedVideoDecodeLinuxGL,AcceleratedVideoEncoder,WaylandWindowDecorations,BraveTreeTab"
      "--disable-features=OutdatedBuildDetector,UseChromeOSDirectVideoDecoder,WebRtcAllowInputVolumeAdjustment"
    ];
    extensions = [ /* optional */ ];
  };

  home.activation.bravePreferences = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    if ${pkgs.procps}/bin/pgrep -x brave >/dev/null 2>&1; then
      echo "Warning: Brave is running; skipping Preferences/Local State patch (close Brave and rebuild to apply)."
    else
      if [ -f "${bravePrefs}" ]; then
        tmp="$(mktemp)"
        ${pkgs.jq}/bin/jq '
          .brave.tabs.vertical_tabs_enabled = true |
          .brave.tabs.vertical_tabs_on_right = true |
          .brave.tabs.vertical_tabs_collapsed = true |
          .brave.tabs.vertical_tabs_floating_enabled = true |
          .brave.tabs.tree_tabs_enabled = true |
          .session.restore_on_startup = 5 |
          .ntp.shortcust_visible = false
        ' "${bravePrefs}" > "$tmp" && mv "$tmp" "${bravePrefs}"
      fi

      if [ -f "${braveLocalState}" ]; then
        tmp="$(mktemp)"
        ${pkgs.jq}/bin/jq '
          .performance_tuning.high_efficiency_mode.state = 2
        ' "${braveLocalState}" > "$tmp" && mv "$tmp" "${braveLocalState}"
      fi
    fi
  '';
}
