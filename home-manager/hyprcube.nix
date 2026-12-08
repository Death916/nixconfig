{
  config,
  pkgs,
  ...
}:

let
  c = config.lib.stylix.colors;
in
{
  programs.hyprcube = {
    enable = true;
    sessionVariable = false;
    themeFile = pkgs.writeText "CubeTheme.qml" ''
      pragma Singleton
      import QtQuick
      import Quickshell

      Singleton {
          readonly property color bg: "#${c.base00}"
          readonly property color bgSubtle: "#${c.base01}"
          readonly property color fg: "#${c.base05}"
          readonly property color fgSubtle: "#${c.base04}"
          readonly property string fontFamily: "${config.stylix.fonts.monospace.name}"
          readonly property int fontSizeLarge: 15
          readonly property int radius: 8
      }
    '';
  };
}
