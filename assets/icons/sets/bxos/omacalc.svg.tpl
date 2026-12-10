<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512"><g transform="translate(256.0 256.0) scale(0.924) translate(-256.0 -261.0)">
  <title>omacalc</title>
  <defs><linearGradient id="main" x1="0" y1="0" x2="0" y2="1"><stop stop-color="{{ icon_orange_hi }}"/><stop offset=".55" stop-color="{{ icon_orange }}"/><stop offset="1" stop-color="{{ icon_green_lo }}"/></linearGradient><linearGradient id="bxp" x1="0" y1="0" x2="0" y2="1"><stop stop-color="#fff"/><stop offset="1" stop-color="{{ icon_paper }}"/></linearGradient><linearGradient id="bxd" x1="0" y1="0" x2="0" y2="1"><stop stop-color="{{ icon_body_hi }}"/><stop offset="1" stop-color="{{ icon_ink }}"/></linearGradient><filter id="bxos-sh" x="-20%" y="-20%" width="140%" height="150%"><feDropShadow dx="0" dy="6.0" stdDeviation="8.0" flood-color="#000" flood-opacity=".38"/></filter>
    <linearGradient id="display" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_orange }}"/>
      <stop offset="1" stop-color="{{ icon_orange_hi }}"/>
    </linearGradient>
  </defs>
<g filter="url(#bxos-sh)">
  <g transform="translate(256 256) scale(1.2) translate(-256 -256)">
    <!-- The body; one hard shadow, as Hype's slides. -->
    <rect x="116" y="76" width="280" height="360" rx="24" fill="{{ icon_shadow_soft }}" transform="translate(0 8)"/>
    <rect x="116" y="76" width="280" height="360" rx="24" fill="url(#bxd)" stroke="{{ icon_edge }}" stroke-width="3"/>
    <!-- Display, with the result right-aligned. -->
    <rect x="140" y="100" width="232" height="84" rx="14" fill="url(#display)"/>
    <rect x="268" y="150" width="82" height="16" rx="8" fill="{{ icon_shadow_soft }}" opacity=".35"/>
    <!-- Keys. -->
    <g fill="{{ icon_edge }}">
      <rect x="140" y="208" width="52" height="46" rx="10"/>
      <rect x="200" y="208" width="52" height="46" rx="10"/>
      <rect x="260" y="208" width="52" height="46" rx="10"/>
      <rect x="320" y="208" width="52" height="46" rx="10"/>
      <rect x="140" y="264" width="52" height="46" rx="10"/>
      <rect x="200" y="264" width="52" height="46" rx="10"/>
      <rect x="260" y="264" width="52" height="46" rx="10"/>
      <rect x="140" y="320" width="52" height="46" rx="10"/>
      <rect x="200" y="320" width="52" height="46" rx="10"/>
      <rect x="260" y="320" width="52" height="46" rx="10"/>
      <rect x="140" y="376" width="112" height="36" rx="10"/>
      <rect x="260" y="376" width="52" height="36" rx="10"/>
    </g>
    <!-- Equals, in the accent, standing out as Omacut's trim handles do. -->
    <rect x="320" y="264" width="52" height="148" rx="12" fill="{{ icon_shadow_soft }}" transform="translate(0 6)"/>
    <rect x="320" y="264" width="52" height="148" rx="12" fill="{{ icon_blue }}"/>
    <rect x="334" y="324" width="24" height="7" rx="3.5" fill="{{ icon_shadow_soft }}" opacity=".45"/>
    <rect x="334" y="341" width="24" height="7" rx="3.5" fill="{{ icon_shadow_soft }}" opacity=".45"/>
  </g>
</g>
</g></svg>
