<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>plain</title>
  <defs><linearGradient id="main" x1="0" y1="0" x2="0" y2="1"><stop stop-color="{{ icon_orange_hi }}"/><stop offset=".55" stop-color="{{ icon_orange }}"/><stop offset="1" stop-color="{{ icon_orange_lo }}"/></linearGradient><linearGradient id="bxp" x1="0" y1="0" x2="0" y2="1"><stop stop-color="#fff"/><stop offset="1" stop-color="{{ icon_paper }}"/></linearGradient><linearGradient id="bxd" x1="0" y1="0" x2="0" y2="1"><stop stop-color="{{ icon_body_hi }}"/><stop offset="1" stop-color="{{ icon_ink }}"/></linearGradient><filter id="bxos-sh" x="-20%" y="-20%" width="140%" height="150%"><feDropShadow dx="0" dy="6.0" stdDeviation="8.0" flood-color="#000" flood-opacity=".38"/></filter>
    
  </defs>
<g filter="url(#bxos-sh)">
  <g transform="translate(256 256) scale(1.2) translate(-256 -256)">
    <!-- The editor; one hard shadow, as Hype's slides. -->
    <rect x="76" y="100" width="360" height="312" rx="20" fill="{{ icon_shadow_soft }}" transform="translate(0 8)"/>
    <rect x="76" y="100" width="360" height="312" rx="20" fill="url(#bxd)" stroke="{{ icon_edge }}" stroke-width="3"/>
    <!-- Line numbers. -->
    <g fill="{{ icon_edge }}">
      <rect x="100" y="140" width="24" height="16" rx="8"/>
      <rect x="100" y="188" width="24" height="16" rx="8"/>
      <rect x="100" y="236" width="24" height="16" rx="8"/>
      <rect x="100" y="284" width="24" height="16" rx="8"/>
      <rect x="100" y="332" width="24" height="16" rx="8"/>
    </g>
    <!-- Keys and their values. -->
    <rect x="148" y="136" width="96" height="24" rx="12" fill="url(#main)"/>
    <rect x="256" y="140" width="128" height="16" rx="8" fill="url(#bxp)"/>
    <rect x="148" y="184" width="128" height="24" rx="12" fill="url(#main)"/>
    <rect x="288" y="188" width="72" height="16" rx="8" fill="url(#bxp)"/>
    <rect x="148" y="236" width="196" height="16" rx="8" fill="{{ icon_ink }}"/>
    <rect x="148" y="280" width="72" height="24" rx="12" fill="url(#main)"/>
    <rect x="232" y="284" width="96" height="16" rx="8" fill="url(#bxp)"/>
    <rect x="148" y="328" width="112" height="24" rx="12" fill="url(#main)"/>
    <!-- The cursor, at the end of the line being written. -->
    <rect x="274" y="306" width="24" height="68" rx="12" fill="{{ icon_shadow_soft }}" transform="translate(0 6)"/>
    <rect x="274" y="306" width="24" height="68" rx="12" fill="{{ icon_mark }}"/>
    <rect x="283" y="326" width="6" height="28" rx="3" fill="{{ icon_shadow_soft }}" opacity=".35"/>
  </g>
</g>
</svg>
